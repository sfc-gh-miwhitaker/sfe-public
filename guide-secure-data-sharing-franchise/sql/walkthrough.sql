/*==============================================================================
  Secure Data Sharing: Franchisor to Franchisee walkthrough
  Pair-programmed by SE Community + Cortex Code | Expires: 2027-02-07

  INSTRUCTIONS: Snowsight > new SQL worksheet > paste > Run All (about 1 minute).
  No edits needed. Runs entirely in ONE account (the franchisor / HQ).

  WHAT GETS CREATED:
    Warehouse SFE_SDS_FRANCHISE_WH (XSMALL, 60s auto-suspend)
    Database  SFE_FRANCHISE_HQ
      Schema PRIVATE: STORES, DAILY_SALES, ROYALTY_STATEMENTS, FRANCHISEE_ENTITLEMENTS
      Schema SHARED:  secure views STORES_V, DAILY_SALES_V, ROYALTY_STATEMENTS_V
      Database roles OPS_READER, FINANCE_READER
    Share SFE_FRANCHISE_SHARE (no consumer accounts added)

  The share has no consumers until you add one in Step 7 (commented out).
  Teardown: sql/teardown.sql
==============================================================================*/

SELECT
    '2027-02-07'::DATE AS expiration_date,
    CURRENT_DATE() AS today,
    DATEDIFF('day', CURRENT_DATE(), '2027-02-07'::DATE) AS days_remaining,
    CASE
        WHEN DATEDIFF('day', CURRENT_DATE(), '2027-02-07'::DATE) < 0
            THEN 'EXPIRED - re-check syntax against current docs before using.'
        WHEN DATEDIFF('day', CURRENT_DATE(), '2027-02-07'::DATE) <= 7
            THEN 'EXPIRING SOON - verify against current docs.'
        ELSE 'ACTIVE'
    END AS guide_status;

------------------------------------------------------------------------------
-- Step 1. HQ builds its own data. Nothing here is shared yet.
------------------------------------------------------------------------------
USE ROLE SYSADMIN;

CREATE WAREHOUSE IF NOT EXISTS SFE_SDS_FRANCHISE_WH
    WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    STATEMENT_TIMEOUT_IN_SECONDS = 600
    COMMENT = 'Secure Data Sharing franchise guide. Pair-programmed by SE Community + Cortex Code';
USE WAREHOUSE SFE_SDS_FRANCHISE_WH;

CREATE DATABASE IF NOT EXISTS SFE_FRANCHISE_HQ
    COMMENT = 'Franchisor (HQ) data for the Secure Data Sharing guide. Expires 2027-02-07';
CREATE SCHEMA IF NOT EXISTS SFE_FRANCHISE_HQ.PRIVATE
    COMMENT = 'Base tables and the entitlement map. Never granted to a share.';
CREATE SCHEMA IF NOT EXISTS SFE_FRANCHISE_HQ.SHARED
    COMMENT = 'Secure views only. This is what franchisees can open.';

CREATE OR REPLACE TABLE SFE_FRANCHISE_HQ.PRIVATE.STORES (
    store_id      VARCHAR,
    franchisee_id VARCHAR,
    store_name    VARCHAR,
    city          VARCHAR,
    state         VARCHAR,
    opened_on     DATE
);

INSERT INTO SFE_FRANCHISE_HQ.PRIVATE.STORES VALUES
    ('S101', 'FG_NORTH', 'Sunny Side #101', 'Duluth',      'MN', '2015-04-01'),
    ('S102', 'FG_NORTH', 'Sunny Side #102', 'Fargo',       'ND', '2018-09-15'),
    ('S201', 'FG_SOUTH', 'Sunny Side #201', 'Mobile',      'AL', '2012-02-20'),
    ('S202', 'FG_SOUTH', 'Sunny Side #202', 'Biloxi',      'MS', '2019-06-01'),
    ('S203', 'FG_SOUTH', 'Sunny Side #203', 'Pensacola',   'FL', '2021-11-11'),
    ('S301', 'FG_WEST',  'Sunny Side #301', 'Boise',       'ID', '2016-03-30'),
    ('S302', 'FG_WEST',  'Sunny Side #302', 'Spokane',     'WA', '2020-08-08');

-- 30 days of invented sales per store.
CREATE OR REPLACE TABLE SFE_FRANCHISE_HQ.PRIVATE.DAILY_SALES AS
SELECT
    s.store_id,
    s.franchisee_id,
    DATEADD('day', -d.n, CURRENT_DATE()) AS business_date,
    300 + UNIFORM(0, 200, RANDOM())      AS guest_checks,
    ROUND(4500 + UNIFORM(0, 3500, RANDOM()), 2) AS net_sales_usd
FROM SFE_FRANCHISE_HQ.PRIVATE.STORES s
CROSS JOIN (SELECT ROW_NUMBER() OVER (ORDER BY SEQ4()) AS n
            FROM TABLE(GENERATOR(ROWCOUNT => 30))) d;

CREATE OR REPLACE TABLE SFE_FRANCHISE_HQ.PRIVATE.ROYALTY_STATEMENTS AS
SELECT
    franchisee_id,
    DATE_TRUNC('month', business_date)        AS statement_month,
    ROUND(SUM(net_sales_usd), 2)              AS net_sales_usd,
    ROUND(SUM(net_sales_usd) * 0.045, 2)      AS royalty_due_usd,
    ROUND(SUM(net_sales_usd) * 0.025, 2)      AS ad_fund_due_usd
FROM SFE_FRANCHISE_HQ.PRIVATE.DAILY_SALES
GROUP BY franchisee_id, DATE_TRUNC('month', business_date);

------------------------------------------------------------------------------
-- Step 2. The entitlement map: which Snowflake account is which franchisee.
-- CURRENT_ACCOUNT() returns the account locator of whoever runs the query.
-- HQ gets '*' (all franchisees). The FG_* locators are placeholders until a
-- real franchisee account exists; replace them with real locators then.
------------------------------------------------------------------------------
CREATE OR REPLACE TABLE SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS (
    consumer_account VARCHAR,
    franchisee_id    VARCHAR
);

INSERT INTO SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS
SELECT CURRENT_ACCOUNT(), '*'
UNION ALL SELECT 'FGNORTH01', 'FG_NORTH'
UNION ALL SELECT 'FGSOUTH01', 'FG_SOUTH'
UNION ALL SELECT 'FGWEST01',  'FG_WEST';

------------------------------------------------------------------------------
-- Step 3. Secure views: the only things a franchisee can open.
-- SECURE hides the view definition and blocks optimizer side channels.
-- Each view returns only rows the querying account is entitled to.
------------------------------------------------------------------------------
CREATE OR REPLACE SECURE VIEW SFE_FRANCHISE_HQ.SHARED.STORES_V AS
SELECT s.store_id, s.franchisee_id, s.store_name, s.city, s.state, s.opened_on
FROM SFE_FRANCHISE_HQ.PRIVATE.STORES s
JOIN SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS e
  ON e.consumer_account = CURRENT_ACCOUNT()
 AND (e.franchisee_id = s.franchisee_id OR e.franchisee_id = '*');

CREATE OR REPLACE SECURE VIEW SFE_FRANCHISE_HQ.SHARED.DAILY_SALES_V AS
SELECT d.store_id, d.franchisee_id, d.business_date, d.guest_checks, d.net_sales_usd
FROM SFE_FRANCHISE_HQ.PRIVATE.DAILY_SALES d
JOIN SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS e
  ON e.consumer_account = CURRENT_ACCOUNT()
 AND (e.franchisee_id = d.franchisee_id OR e.franchisee_id = '*');

CREATE OR REPLACE SECURE VIEW SFE_FRANCHISE_HQ.SHARED.ROYALTY_STATEMENTS_V AS
SELECT r.franchisee_id, r.statement_month, r.net_sales_usd, r.royalty_due_usd, r.ad_fund_due_usd
FROM SFE_FRANCHISE_HQ.PRIVATE.ROYALTY_STATEMENTS r
JOIN SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS e
  ON e.consumer_account = CURRENT_ACCOUNT()
 AND (e.franchisee_id = r.franchisee_id OR e.franchisee_id = '*');

------------------------------------------------------------------------------
-- Step 4. Database roles split the package into tiers.
-- OPS_READER: store list and daily sales (restaurant operators).
-- FINANCE_READER: royalty statements (franchisee back office).
------------------------------------------------------------------------------
CREATE DATABASE ROLE IF NOT EXISTS SFE_FRANCHISE_HQ.OPS_READER;
CREATE DATABASE ROLE IF NOT EXISTS SFE_FRANCHISE_HQ.FINANCE_READER;

GRANT USAGE ON SCHEMA SFE_FRANCHISE_HQ.SHARED TO DATABASE ROLE SFE_FRANCHISE_HQ.OPS_READER;
GRANT SELECT ON VIEW SFE_FRANCHISE_HQ.SHARED.STORES_V TO DATABASE ROLE SFE_FRANCHISE_HQ.OPS_READER;
GRANT SELECT ON VIEW SFE_FRANCHISE_HQ.SHARED.DAILY_SALES_V TO DATABASE ROLE SFE_FRANCHISE_HQ.OPS_READER;

GRANT USAGE ON SCHEMA SFE_FRANCHISE_HQ.SHARED TO DATABASE ROLE SFE_FRANCHISE_HQ.FINANCE_READER;
GRANT SELECT ON VIEW SFE_FRANCHISE_HQ.SHARED.ROYALTY_STATEMENTS_V TO DATABASE ROLE SFE_FRANCHISE_HQ.FINANCE_READER;

------------------------------------------------------------------------------
-- Step 5. Test what each franchisee would see, from HQ, before sharing.
-- SIMULATED_DATA_SHARING_CONSUMER makes CURRENT_ACCOUNT() inside a secure
-- view act like the named consumer. The running role must own the views.
------------------------------------------------------------------------------
SELECT 'HQ (no simulation)' AS viewer, franchisee_id, COUNT(*) AS stores
FROM SFE_FRANCHISE_HQ.SHARED.STORES_V GROUP BY franchisee_id ORDER BY franchisee_id;

ALTER SESSION SET SIMULATED_DATA_SHARING_CONSUMER = 'FGSOUTH01';
SELECT 'Simulating FGSOUTH01' AS viewer, franchisee_id, COUNT(*) AS stores
FROM SFE_FRANCHISE_HQ.SHARED.STORES_V GROUP BY franchisee_id ORDER BY franchisee_id;

ALTER SESSION SET SIMULATED_DATA_SHARING_CONSUMER = 'NOTAFRANCHISEE';
SELECT 'Simulating an unmapped account' AS viewer, COUNT(*) AS rows_visible
FROM SFE_FRANCHISE_HQ.SHARED.DAILY_SALES_V;

ALTER SESSION UNSET SIMULATED_DATA_SHARING_CONSUMER;

------------------------------------------------------------------------------
-- Step 6. Package it: create the share and put the database roles in it.
-- Creating a share needs ACCOUNTADMIN or the global CREATE SHARE privilege.
------------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;

CREATE SHARE IF NOT EXISTS SFE_FRANCHISE_SHARE
    COMMENT = 'Franchisor to franchisee package. Secure views only. Expires 2027-02-07';

GRANT USAGE ON DATABASE SFE_FRANCHISE_HQ TO SHARE SFE_FRANCHISE_SHARE;
GRANT DATABASE ROLE SFE_FRANCHISE_HQ.OPS_READER TO SHARE SFE_FRANCHISE_SHARE;
GRANT DATABASE ROLE SFE_FRANCHISE_HQ.FINANCE_READER TO SHARE SFE_FRANCHISE_SHARE;

SHOW GRANTS TO SHARE SFE_FRANCHISE_SHARE;

------------------------------------------------------------------------------
-- Step 7. Add a franchisee (needs a real second account; left commented).
------------------------------------------------------------------------------
-- Provider (HQ), same region as the franchisee:
--   UPDATE SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS
--      SET consumer_account = '<real locator>' WHERE franchisee_id = 'FG_SOUTH';
--   ALTER SHARE SFE_FRANCHISE_SHARE ADD ACCOUNTS = <org_name>.<account_name>;
--
-- Consumer (franchisee), in their own account:
--   CREATE DATABASE FRANCHISE_HQ FROM SHARE <org_name>.<hq_account_name>.SFE_FRANCHISE_SHARE;
--   GRANT DATABASE ROLE FRANCHISE_HQ.OPS_READER TO ROLE RESTAURANT_OPS;
--   GRANT DATABASE ROLE FRANCHISE_HQ.FINANCE_READER TO ROLE BACK_OFFICE;
--
-- Ending the agreement (access stops on the next query):
--   ALTER SHARE SFE_FRANCHISE_SHARE REMOVE ACCOUNTS = <org_name>.<account_name>;

------------------------------------------------------------------------------
-- Step 8. Result: what is in the package and what HQ sees.
------------------------------------------------------------------------------
USE ROLE SYSADMIN;
SELECT
    'Secure Data Sharing franchise guide' AS guide,
    (SELECT COUNT(*) FROM SFE_FRANCHISE_HQ.SHARED.STORES_V)      AS stores_hq_sees,
    (SELECT COUNT(*) FROM SFE_FRANCHISE_HQ.SHARED.DAILY_SALES_V) AS sales_rows_hq_sees,
    (SELECT COUNT(*) FROM SFE_FRANCHISE_HQ.SHARED.ROYALTY_STATEMENTS_V) AS statements_hq_sees,
    'Share SFE_FRANCHISE_SHARE is ready. Add a franchisee account in Step 7.' AS next_step;
