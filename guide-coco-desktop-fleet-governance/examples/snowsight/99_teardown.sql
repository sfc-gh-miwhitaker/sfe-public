/*
 * 99_teardown.sql: remove the demo objects from 02, 03, 04, and 05.
 * Pair-programmed by SE Community + Cortex Code
 * Guide: guide-coco-desktop-fleet-governance (Expires: 2027-01-29)
 *
 * Keeps SNOWFLAKE_EXAMPLE (shared) and the access controls from 01, which are meant to stay.
 * Run the commented lines only if you also want 01 and 04 removed.
 */

USE ROLE ACCOUNTADMIN;

-- A session policy cannot be dropped while attached. Detach it wherever you attached it:
-- ALTER USER <user_name> UNSET SESSION POLICY;
-- ALTER ACCOUNT UNSET SESSION POLICY;

ALTER TABLE IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS
  MODIFY COLUMN email UNSET MASKING POLICY;
DROP TABLE IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS;
DROP MASKING POLICY IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.MASK_FROM_AGENTS;
DROP SESSION POLICY IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SESSION_POLICY;
DROP RESTRICTED SESSION SCOPE IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SCOPE;

-- From 05: the team profile and the published skill. Publishing also created a COCO_SYNC_<n>
-- stage; dropping the schema below removes it. Users who installed the skill keep a local copy
-- until they remove it with `cortex skill catalog remove governed-sql-review`.
DROP AGENT IF EXISTS CORTEX_CODE.CONFIG.ANALYST_PROFILE;
-- Even ACCOUNTADMIN must own an extension to drop it, so take ownership first.
-- The block skips this when the skill was never published or is already gone.
EXECUTE IMMEDIATE $$
BEGIN
  GRANT OWNERSHIP ON CORTEX EXTENSION SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW
    TO ROLE ACCOUNTADMIN REVOKE CURRENT GRANTS;
  DROP CORTEX EXTENSION IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW;
  RETURN 'Extension dropped';
EXCEPTION
  WHEN OTHER THEN RETURN 'Extension not present, skipped: ' || SQLERRM;
END;
$$;

DROP SCHEMA IF EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE;

-- Optional: remove the 01 and 04 controls too.
-- DROP AGENT IF EXISTS CORTEX_CODE.CONFIG.DEFAULT;
-- DROP ROLE IF EXISTS COCO_AUDIT_REVIEWER;
-- DROP ROLE IF EXISTS COCO_PROFILE_ADMIN;
-- DROP ROLE IF EXISTS COCO_MANAGED_DEVICE_USERS;
-- GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE PUBLIC;   -- only if you revoked it in 01
