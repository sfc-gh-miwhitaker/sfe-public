/*
 * 02_agent_session_scope.sql: a privilege ceiling for every CoCo session.
 * Pair-programmed by SE Community + Cortex Code
 * Guide: guide-coco-desktop-fleet-governance (Expires: 2027-01-29)
 *
 * A Restricted Session Scope (RSS) on a session policy applies only while an agent is active
 * (CoCo CLI, Desktop, or Snowsight; CoWork; managed MCP). It caps what the agent can do with
 * the user's roles; it never grants anything. The same user keeps full RBAC in a worksheet.
 * A user can narrow a chat further but cannot remove this ceiling.
 *
 * This scope: read data and use AI objects anywhere the user's roles allow, write only in the
 * user's personal database, and never act as ACCOUNTADMIN, SECURITYADMIN, SYSADMIN, or ORGADMIN.
 */

USE ROLE ACCOUNTADMIN;

CREATE DATABASE IF NOT EXISTS SNOWFLAKE_EXAMPLE
  COMMENT = 'DEMO: shared database for SE Community examples';
CREATE SCHEMA IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE
  COMMENT = 'DEMO: CoCo fleet governance examples (Expires: 2027-01-29)';

CREATE RESTRICTED SESSION SCOPE IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SCOPE
  COMMENT = 'DEMO: CoCo agent ceiling, read plus AI, personal-database writes, no admin roles (Expires: 2027-01-29)'
  AS $$
extend: [SNOWFLAKE$DATA_READ_WITH_AI]
privilege_scopes:
  allowed_privileges:
    - privileges: [data write]
      databases: [USER$]
role_scopes:
  blocked_roles: [ACCOUNTADMIN, SECURITYADMIN, SYSADMIN, ORGADMIN]
$$;

CREATE SESSION POLICY IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SESSION_POLICY
  AGENT_RESTRICTED_SESSION_SCOPE = 'SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SCOPE'
  COMMENT = 'DEMO: applies COCO_AGENT_SCOPE whenever an agent is active (Expires: 2027-01-29)';

DESCRIBE RESTRICTED SESSION SCOPE SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SCOPE;

-- Attach to one pilot user first. A user-level session policy replaces the account-level one
-- for that user, including its idle timeouts, so copy any timeout settings you rely on.
-- ALTER USER <user_name> SET SESSION POLICY SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SESSION_POLICY;

-- Then the account, once the pilot is clean.
-- ALTER ACCOUNT SET SESSION POLICY SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.COCO_AGENT_SESSION_POLICY;

-- From inside a CoCo chat, the agent can confirm the ceiling it is running under:
-- SELECT SYS_CONTEXT('SNOWFLAKE$SESSION', 'ACTIVE_RESTRICTED_SESSION_SCOPES');
