/*
 * Cross-cloud account replication: verify, then (optionally) cut over to Azure
 * Pair-programmed by SE Community + Cortex Code
 *
 * Sections A and B are read-only. Section C makes Azure the primary: run it only
 * in a planned change window, as ACCOUNTADMIN. Each step names the account it runs in.
 */

USE ROLE ACCOUNTADMIN;

-- A. Replication health (Azure account) ---------------------------------------
SHOW FAILOVER GROUPS;   -- is_primary = false here; next_scheduled_refresh populated

SELECT phase_name, start_time, end_time
  FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.REPLICATION_GROUP_REFRESH_HISTORY('ACCOUNT_FG'))
 ORDER BY start_time DESC
 LIMIT 5;

-- Snapshot time of the last completed refresh; use it in section B on the AWS side.
SELECT primary_snapshot_timestamp, end_time
  FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.REPLICATION_GROUP_REFRESH_HISTORY('ACCOUNT_FG'))
 WHERE phase_name = 'COMPLETED'
 ORDER BY end_time DESC
 LIMIT 1;

-- Replication lag (sawtooth: each peak is your worst-case recovery point).
SELECT timestamp, lag_seconds, primary_snapshot_timestamp
  FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.REPLICATION_GROUP_LAG_HISTORY(REPLICATION_GROUP_NAME => 'ACCOUNT_FG'))
 ORDER BY timestamp DESC
 LIMIT 50;

-- Replication spend (credits and bytes), last 30 days. Billed here, in the target.
-- ACCOUNT_USAGE has latency; recent refreshes can take a few hours to appear.
SELECT replication_group_name, SUM(credits_used) AS credits, SUM(bytes_transferred) AS bytes
  FROM SNOWFLAKE.ACCOUNT_USAGE.REPLICATION_GROUP_USAGE_HISTORY
 WHERE start_time >= DATEADD('day', -30, CURRENT_TIMESTAMP())
 GROUP BY replication_group_name;

-- B. Optional spot check of one table (Snowflake already verifies file hashes and
--    row/byte counts on every refresh; this is for auditors). Run in both accounts,
--    adding AT(TIMESTAMP => '<primary_snapshot_ts>'::TIMESTAMP_LTZ) on the AWS side.
-- SELECT HASH_AGG(*) FROM <db>.<schema>.<table>;

-- C. Cut over: Azure becomes primary ---------------------------------------------
-- 1. (AWS account) Stop writes to everything in the group. Reversible until step 5
--    with ALTER FAILOVER GROUP ACCOUNT_FG UNSET READ_ONLY;
-- ALTER FAILOVER GROUP ACCOUNT_FG SET READ_ONLY = TRUE;
-- 2. (AWS account) Cancel in-flight writers; run both statements in one session.
-- SHOW DATABASES IN FAILOVER GROUP ACCOUNT_FG;
-- SELECT SYSTEM$CANCEL_QUERY(q.query_id)
--   FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.QUERY_HISTORY()) q
--  WHERE q.execution_status = 'RUNNING'
--    AND q.database_name IN (SELECT "name" FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));
-- 3. (Azure account) Confirm is_primary_read_only = TRUE on the AWS primary row.
-- SHOW FAILOVER GROUPS;
-- 4. (Azure account) Confirm no refresh is in progress (expect zero rows), then run
--    the final refresh and wait for it to reach COMPLETED.
-- SELECT phase_name, start_time, job_uuid
--   FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.REPLICATION_GROUP_REFRESH_HISTORY('ACCOUNT_FG'))
--  WHERE end_time IS NULL;
-- ALTER FAILOVER GROUP ACCOUNT_FG REFRESH;
-- 5. (Azure account) Promote data and the client URL together. The read-only flag
--    on AWS clears automatically when AWS becomes the secondary.
-- ALTER FAILOVER GROUP ACCOUNT_FG PRIMARY;
-- ALTER CONNECTION PRIMARY_CONN PRIMARY;
-- 6. (Azure account) Check dynamic tables: the first refresh after failover can be
--    a full refresh or a reinitialization.
-- 7. (AWS account) AWS is now the secondary. Resume refreshes to keep a fallback.
-- ALTER FAILOVER GROUP ACCOUNT_FG RESUME;
-- 8. Confirm clients land in Azure: connect through the connection URL and run
-- SELECT CURRENT_REGION();
