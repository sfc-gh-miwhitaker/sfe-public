/*
 * 05_profiles_and_skills.sql: ship approved workflows as a profile with a governed skill.
 * Pair-programmed by SE Community + Cortex Code
 * Guide: guide-coco-desktop-fleet-governance (Expires: 2027-01-29)
 *
 * Split of duties:
 *   - Snowflake admin: creates COCO_PROFILE_ADMIN, decides who reads which skills, certifies.
 *   - Platform team (COCO_PROFILE_ADMIN): keeps skills in Git, publishes them to the Skills
 *     Catalog, and maintains profiles.
 * A profile is guidance, not a security control. Users need USAGE on the profile and READ on
 * each skill. Run section by section as ACCOUNTADMIN unless noted.
 */

USE ROLE ACCOUNTADMIN;

-- 1. A profile-admin role, so profile and skill work does not need ACCOUNTADMIN.
CREATE ROLE IF NOT EXISTS COCO_PROFILE_ADMIN
  COMMENT = 'Maintains CoCo profiles and governed skills (guide-coco-desktop-fleet-governance)';
CREATE DATABASE IF NOT EXISTS CORTEX_CODE;
CREATE SCHEMA IF NOT EXISTS CORTEX_CODE.CONFIG;
GRANT USAGE ON DATABASE CORTEX_CODE TO ROLE COCO_PROFILE_ADMIN;
GRANT USAGE ON SCHEMA CORTEX_CODE.CONFIG TO ROLE COCO_PROFILE_ADMIN;
GRANT CREATE AGENT ON SCHEMA CORTEX_CODE.CONFIG TO ROLE COCO_PROFILE_ADMIN;

-- A schema for governed skills. Publishing needs CREATE CORTEX EXTENSION on it.
CREATE SCHEMA IF NOT EXISTS SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE
  COMMENT = 'DEMO: CoCo fleet governance examples (Expires: 2027-01-29)';
GRANT USAGE ON DATABASE SNOWFLAKE_EXAMPLE TO ROLE COCO_PROFILE_ADMIN;
GRANT USAGE ON SCHEMA SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE TO ROLE COCO_PROFILE_ADMIN;
GRANT CREATE CORTEX EXTENSION ON SCHEMA SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE TO ROLE COCO_PROFILE_ADMIN;
-- GRANT ROLE COCO_PROFILE_ADMIN TO USER <platform_team_user>;

-- 2. Publish the skill from the platform team's checkout, as COCO_PROFILE_ADMIN, from the
--    guide folder. Each publish creates a new version (VERSION$1, VERSION$2, ...) and a
--    security scan; others cannot install a version whose scan failed or is pending.
--      cortex skill catalog publish examples/skills/governed-sql-review \
--        --push-to-fqn SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW \
--        --discoverable false --roles <team_role>
--    Publishing also creates a COCO_SYNC_<n> stage in the same schema for the files.
SHOW CORTEX EXTENSIONS IN SCHEMA SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE;

-- 3. Which version are users getting, and why? effective_version is the version served;
--    action_required is TRUE when the newest version is held back (scan or certification).
--    Run after step 2 publishes the skill; before that the extension does not exist.
-- DESCRIBE CORTEX EXTENSION SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW;

-- Certify a reviewed version so the catalog prefers it.
-- ALTER CORTEX EXTENSION SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW VERSION VERSION$1
--   SET TAG SNOWFLAKE.CORE.CERTIFICATION_STATUS = 'CERTIFIED';

-- 4. A team profile that pins the skill version. The name must match the SKILL.md front matter.
--    Never CREATE OR REPLACE an existing profile: it can change ownership and drop grants.
CREATE AGENT IF NOT EXISTS CORTEX_CODE.CONFIG.ANALYST_PROFILE
  PROFILE = '{"display_name": "Analyst"}'
  COMMENT = 'DEMO: team profile with a governed skill (Expires: 2027-01-29)'
  FROM SPECIFICATION
  $$
  models:
    orchestration: auto
  instructions:
    orchestration: |
      Work only inside the current project folder. If a task needs a file from elsewhere,
      ask the user to attach it.
  skills:
    - name: governed-sql-review
      source:
        type: CORTEX_EXTENSION
        path: SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW
        version: VERSION$1
  $$;

-- A stage is the other documented skill source in a profile:
--   source: { type: STAGE, path: "@DB.SCHEMA.STAGE/governed-sql-review/" }
-- In the test for this guide (CoCo CLI 1.2.18) the catalog skill loaded and a stage skill did not.

-- 5. Give each team exactly one profile, plus READ on its skills.
-- GRANT USAGE ON DATABASE CORTEX_CODE TO ROLE <team_role>;
-- GRANT USAGE ON SCHEMA CORTEX_CODE.CONFIG TO ROLE <team_role>;
-- GRANT USAGE ON AGENT CORTEX_CODE.CONFIG.ANALYST_PROFILE TO ROLE <team_role>;
-- GRANT READ ON CORTEX EXTENSION SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE.GOVERNED_SQL_REVIEW TO ROLE <team_role>;

-- 6. Change control: save the definition before any update, and review who uses it.
DESCRIBE AGENT CORTEX_CODE.CONFIG.ANALYST_PROFILE;
SHOW GRANTS ON AGENT CORTEX_CODE.CONFIG.ANALYST_PROFILE;
SHOW AGENTS IN SCHEMA CORTEX_CODE.CONFIG;

-- To roll a new skill version out, publish it, review DESCRIBE, then change the pin. Updating
-- replaces the whole specification, so include every field you want to keep.
-- ALTER AGENT CORTEX_CODE.CONFIG.ANALYST_PROFILE
--   MODIFY LIVE VERSION SET SPECIFICATION = $$ ...full specification with version: VERSION$2... $$;
