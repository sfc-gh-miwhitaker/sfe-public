/*
 * 04_audit.sql: prove what CoCo did, for a security review.
 * Pair-programmed by SE Community + Cortex Code
 * Guide: guide-coco-desktop-fleet-governance (Expires: 2027-01-29)
 *
 * CoCo writes prompt and tool-call spans to SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS in the
 * account that serves the agent (for the CLI, its Agent Connection, which can differ from
 * its SQL Connection). Tool arguments are stored as JSON text, so the path filter in query 2
 * works on every OS. Snowflake documents trace delivery as best effort, so treat these
 * queries as investigation evidence, not a complete log; the usage view is the source of
 * truth for credits. Reading the event table needs SNOWFLAKE.AI_OBSERVABILITY_READER; the
 * usage view needs IMPORTED PRIVILEGES. Both go to a dedicated reviewer role below.
 */

USE ROLE ACCOUNTADMIN;

CREATE ROLE IF NOT EXISTS COCO_AUDIT_REVIEWER
  COMMENT = 'Reads CoCo prompt and tool-call traces (guide-coco-desktop-fleet-governance)';
GRANT APPLICATION ROLE SNOWFLAKE.AI_OBSERVABILITY_READER TO ROLE COCO_AUDIT_REVIEWER;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE COCO_AUDIT_REVIEWER;
-- GRANT ROLE COCO_AUDIT_REVIEWER TO USER <reviewer_user>;

-- 1. Recent prompts: who, under which role, which model.
SELECT
    TIMESTAMP,
    RESOURCE_ATTRIBUTES['snow.user.name']::STRING                                   AS user_name,
    RESOURCE_ATTRIBUTES['snow.session.role.primary.name']::STRING                   AS role_name,
    RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.model']::STRING         AS model,
    LEFT(RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.query']::STRING, 200) AS prompt_start
FROM SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS
WHERE RECORD_TYPE = 'SPAN'
  AND RECORD:name::STRING = 'CodingAgent.Step-0'
  AND TIMESTAMP >= DATEADD('day', -7, CURRENT_TIMESTAMP())
ORDER BY TIMESTAMP DESC
LIMIT 200;

-- 2. Tool calls that ran on the laptop (is_client_side) and named a protected folder.
--    Covers read, write, edit, grep, glob, bash, and MCP calls on every OS, including
--    Windows, where no OS control blocks reads. Tool names and arguments are JSON text.
SELECT
    TIMESTAMP,
    RESOURCE_ATTRIBUTES['snow.user.name']::STRING                                          AS user_name,
    RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.name']::STRING   AS tools,
    LEFT(RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.argument.value']::STRING, 300) AS arguments
FROM SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS
WHERE RECORD_TYPE = 'SPAN'
  AND RECORD:name::STRING LIKE 'CodingAgent.Step-%'
  AND RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.is_client_side']::STRING ILIKE '%true%'
  AND RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.argument.value']::STRING
      ILIKE ANY ('%/Downloads%', '%\\\\Downloads%', '%/Documents%', '%\\\\Documents%', '%/Desktop%', '%\\\\Desktop%')
  AND TIMESTAMP >= DATEADD('day', -30, CURRENT_TIMESTAMP())
ORDER BY TIMESTAMP DESC
LIMIT 500;

-- 3. Client-side tool use per user, last 30 days: who leans on local files and shell.
SELECT
    RESOURCE_ATTRIBUTES['snow.user.name']::STRING AS user_name,
    t.value::STRING                               AS tool,
    COUNT(*)                                      AS calls
FROM SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS e,
     LATERAL FLATTEN(input => TRY_PARSE_JSON(e.RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.name']::STRING)) t
WHERE e.RECORD_TYPE = 'SPAN'
  AND e.RECORD:name::STRING LIKE 'CodingAgent.Step-%'
  AND e.RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.is_client_side']::STRING ILIKE '%true%'
  AND e.TIMESTAMP >= DATEADD('day', -30, CURRENT_TIMESTAMP())
GROUP BY 1, 2
ORDER BY calls DESC
LIMIT 100;

-- 4. Credits by surface and user: the source of truth for usage.
SELECT interface, user_name, COUNT(*) AS requests, ROUND(SUM(token_credits), 2) AS credits
FROM SNOWFLAKE.ACCOUNT_USAGE.SNOWFLAKE_COCO_USAGE_HISTORY
WHERE usage_time >= DATEADD('day', -30, CURRENT_TIMESTAMP())
GROUP BY 1, 2
ORDER BY credits DESC
LIMIT 100;

-- 5. Which skills ran, by user, last 30 days.
--    Server-side skills (Snowsight, agents) emit ServerSkillTool_<name> spans with the source
--    category and the version served. Client-side skills (CLI, Desktop) emit ToolCall-skill spans
--    with the source type only, so their names come from the skill tool's arguments.
SELECT
    RESOURCE_ATTRIBUTES['snow.user.name']::STRING                                         AS user_name,
    'server'                                                                             AS runs_on,
    REPLACE(RECORD:name::STRING, 'ServerSkillTool_', '')                                   AS skill,
    RECORD_ATTRIBUTES['snow.ai.observability.agent.tool.server_skill.source_category']::STRING AS source,
    RECORD_ATTRIBUTES['snow.ai.observability.object.version.name']::STRING                 AS version,
    COUNT(*)                                                                             AS uses
FROM SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS
WHERE RECORD_TYPE = 'SPAN'
  AND RECORD:name::STRING LIKE 'ServerSkillTool\\_%' ESCAPE '\\'
  AND TIMESTAMP >= DATEADD('day', -30, CURRENT_TIMESTAMP())
GROUP BY 1, 2, 3, 4, 5
UNION ALL
SELECT
    RESOURCE_ATTRIBUTES['snow.user.name']::STRING,
    'client',
    LEFT(RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.argument.value']::STRING, 120),
    NULL,
    NULL,
    COUNT(*)
FROM SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS
WHERE RECORD_TYPE = 'SPAN'
  AND RECORD:name::STRING LIKE 'CodingAgent.Step-%'
  AND RECORD_ATTRIBUTES['snow.ai.observability.agent.planning.tool_selection.name']::STRING ILIKE '%"skill"%'
  AND TIMESTAMP >= DATEADD('day', -30, CURRENT_TIMESTAMP())
GROUP BY 1, 2, 3
ORDER BY uses DESC
LIMIT 200;

-- 6. Which roles can reach CoCo at all.
SHOW GRANTS OF DATABASE ROLE SNOWFLAKE.CORTEX_USER;
SHOW GRANTS OF DATABASE ROLE SNOWFLAKE.CORTEX_AGENT_USER;
