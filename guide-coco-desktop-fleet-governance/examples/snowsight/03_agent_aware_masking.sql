/*
 * 03_agent_aware_masking.sql: hide sensitive columns from agents, not from people.
 * Pair-programmed by SE Community + Cortex Code
 * Guide: guide-coco-desktop-fleet-governance (Expires: 2027-01-29)
 *
 * SYS_CONTEXT('SNOWFLAKE$CURRENT', 'IS_AGENT_ACTIVATED') is TRUE when CoCo (or another agent)
 * runs the query. It returns VARCHAR 'TRUE'/'FALSE', or BOOLEAN with the 2026_06 bundle;
 * the cast to BOOLEAN works for both.
 * The RSS in 02 controls which databases and operations an agent reaches; this controls
 * which column values it sees inside them. Uses a demo table with invented rows.
 */

USE ROLE ACCOUNTADMIN;

CREATE SCHEMA IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE
  COMMENT = 'DEMO: CoCo fleet governance examples (Expires: 2027-01-29)';

CREATE TABLE IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS (
  customer_id NUMBER,
  full_name   STRING,
  email       STRING
) COMMENT = 'DEMO: invented contacts for agent-aware masking (Expires: 2027-01-29)';

INSERT INTO SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS (customer_id, full_name, email)
SELECT column1, column2, column3
FROM VALUES (1, 'Avery Example', 'avery@example.com'), (2, 'Jordan Sample', 'jordan@example.com')
WHERE NOT EXISTS (SELECT 1 FROM SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS);

CREATE MASKING POLICY IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.MASK_FROM_AGENTS
  AS (val STRING) RETURNS STRING ->
  CASE
    WHEN SYS_CONTEXT('SNOWFLAKE$CURRENT', 'IS_AGENT_ACTIVATED')::BOOLEAN THEN '***MASKED FOR AGENTS***'
    ELSE val
  END
  COMMENT = 'DEMO: masks a column whenever an agent runs the query (Expires: 2027-01-29)';

ALTER TABLE SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS
  MODIFY COLUMN email SET MASKING POLICY SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.MASK_FROM_AGENTS;

-- In this worksheet you see real emails. Ask CoCo to run the same query and it sees the mask.
SELECT customer_id, full_name, email,
       SYS_CONTEXT('SNOWFLAKE$CURRENT', 'IS_AGENT_ACTIVATED') AS agent_active
FROM SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.CUSTOMER_CONTACTS
ORDER BY customer_id;
