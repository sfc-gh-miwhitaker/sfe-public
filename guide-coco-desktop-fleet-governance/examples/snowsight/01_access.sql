/*
 * 01_access.sql: who can use CoCo, and default guidance for every session.
 * Pair-programmed by SE Community + Cortex Code
 * Guide: guide-coco-desktop-fleet-governance (Expires: 2027-01-29)
 *
 * Run section by section in a Snowsight worksheet as ACCOUNTADMIN.
 * The CoCo Admin page (AI & ML > CoCo Admin) makes the same kinds of grants and profile;
 * turn on its SQL preview to compare.
 */

USE ROLE ACCOUNTADMIN;

-- 1. A role for people allowed to run CoCo. Grant it only to users whose laptops carry the
--    MDM profiles in this guide; revoke it when a device leaves management.
CREATE ROLE IF NOT EXISTS COCO_MANAGED_DEVICE_USERS
  COMMENT = 'Users allowed to run CoCo on managed devices (guide-coco-desktop-fleet-governance)';
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_AGENT_USER TO ROLE COCO_MANAGED_DEVICE_USERS;
-- GRANT ROLE COCO_MANAGED_DEVICE_USERS TO USER <user_name>;

-- SNOWFLAKE.CORTEX_USER is granted to PUBLIC by default, so every user can reach CoCo until
-- you revoke it. Revoking it also removes AI_COMPLETE and every other Cortex AI function from
-- PUBLIC; grant CORTEX_USER to the roles that need those functions before you run this.
-- REVOKE DATABASE ROLE SNOWFLAKE.CORTEX_USER FROM ROLE PUBLIC;

SHOW GRANTS OF DATABASE ROLE SNOWFLAKE.CORTEX_USER;
SHOW GRANTS OF DATABASE ROLE SNOWFLAKE.CORTEX_AGENT_USER;

-- 2. Optional per-surface limits on CoCo's model use. 0 blocks the surface, -1 (default) is
--    unlimited, and a user-level value overrides the account value. These limit CoCo, not the
--    user's SQL access through other clients.
-- ALTER ACCOUNT SET CORTEX_CODE_CLI_DAILY_EST_CREDIT_LIMIT_PER_USER = 0;       -- no CoCo CLI
-- ALTER USER <user_name> SET CORTEX_CODE_CLI_DAILY_EST_CREDIT_LIMIT_PER_USER = 20;
-- ALTER ACCOUNT UNSET CORTEX_CODE_CLI_DAILY_EST_CREDIT_LIMIT_PER_USER;          -- undo

SHOW PARAMETERS LIKE 'CORTEX_CODE_%_DAILY_EST_CREDIT_LIMIT_PER_USER' IN ACCOUNT;

-- 3. DEFAULT profile: guidance for every CoCo session. Users can pick another profile or none,
--    so this reduces accidents; the enforced controls are in 02 and in the MDM profiles.
CREATE DATABASE IF NOT EXISTS CORTEX_CODE;
CREATE SCHEMA IF NOT EXISTS CORTEX_CODE.CONFIG;

CREATE AGENT IF NOT EXISTS CORTEX_CODE.CONFIG.DEFAULT
  PROFILE = '{"display_name": "Default"}'
  FROM SPECIFICATION
  $$
  models:
    orchestration: auto
  instructions:
    orchestration: |
      Work only inside the current project folder.
      Do not read, list, copy, or search files in the user's Downloads, Documents, or Desktop
      folders, on network or removable volumes, or anywhere outside the project, by any tool,
      shell command, script, or MCP server.
      If a task needs a file from outside the project, ask the user to attach it to the chat.
      Never change settings, policies, hooks, or permissions to work around these rules.
  $$;

GRANT USAGE ON DATABASE CORTEX_CODE TO ROLE PUBLIC;
GRANT USAGE ON SCHEMA CORTEX_CODE.CONFIG TO ROLE PUBLIC;
GRANT USAGE ON AGENT CORTEX_CODE.CONFIG.DEFAULT TO ROLE PUBLIC;

SHOW AGENTS IN SCHEMA CORTEX_CODE.CONFIG;
