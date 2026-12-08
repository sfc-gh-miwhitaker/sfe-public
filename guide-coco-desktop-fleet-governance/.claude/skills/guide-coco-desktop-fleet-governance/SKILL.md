---
name: guide-coco-desktop-fleet-governance
description: "Maintain the admin guide for governing a CoCo (Cortex Code) Desktop rollout: role grants and per-surface limits, admin Restricted Session Scope and agent-aware masking, CoCo managed settings via MDM (history off, read-only SQL, no bypass, no MCP), cross-region data flow, macOS PPPC folder deny, Windows CFA and Purview, observability audit of client-side tool calls, and the bypass threat model."
---

# CoCo Desktop Fleet Governance Guide

Pair-programmed by SE Community + Cortex Code

## Purpose

Answer the question behind "can an org admin stop CoCo accessing users'
Downloads?": a rollout baseline that says what each control enforces, what a
user can undo, and how to prove the controls work.

## Architecture

Access (CORTEX_AGENT_USER role, CORTEX_CODE_*_DAILY_EST_CREDIT_LIMIT_PER_USER,
DEFAULT profile as guidance)
-> Snowflake ceiling (session policy AGENT_RESTRICTED_SESSION_SCOPE, masking on
IS_AGENT_ACTIVATED, managed `sql` read-only)
-> CoCo policy (managed-settings.json as CortexManagedSettingsBase64 via MDM)
-> OS (macOS PPPC deny for com.snowflake.coco; Windows CFA, Purview)
-> proof (SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS, red-team script).

## Key Files

| File | Role |
| --- | --- |
| `README.md` | Eight-section baseline plus 3b (profiles, skills), bypass table B1-B22 |
| `ELI5.md` | Plain-language version |
| `examples/snowsight/01_access.sql` | Role, limits (commented), DEFAULT profile |
| `examples/snowsight/02_agent_session_scope.sql` | RSS object and session policy |
| `examples/snowsight/03_agent_aware_masking.sql` | Demo table and agent mask |
| `examples/snowsight/04_audit.sql` | Reviewer role, prompt, tool-call, and skill audit, credits |
| `examples/snowsight/05_profiles_and_skills.sql` | Profile-admin role, catalog skill, pinned team profile |
| `examples/skills/governed-sql-review/SKILL.md` | Sample skill; reply starts with a load marker |
| `examples/snowsight/99_teardown.sql` | Removes demo objects |
| `examples/managed-settings.json` | CoCo policy source for the base64 blob |
| `examples/macos/*.mobileconfig` | PPPC deny and forced CoCo prefs |
| `examples/windows/*` | HKLM policy and Controlled Folder Access |
| `tests/redteam-macos.sh` | Bypass probes, run inside the CoCo agent |
| `tests/test_guide.py` | Artifact and documentation invariants |

## Extension Playbook

- **Add a bypass:** add the README row (what it defeats, mitigation), a probe
  in `tests/redteam-macos.sh` if it is testable on macOS, and bump the range in
  `test_bypass_rows_are_complete`.
- **Change the CoCo policy:** edit `managed-settings.json`, run
  `cortex managed-settings encode`, replace the blob in both the
  mobileconfig and the .reg, and run the unit tests.
- **Re-test RSS:** attach `COCO_AGENT_SESSION_POLICY` to the test user, run a
  CoCo agent with `--allowed-tools SQL`, check
  `ACTIVE_RESTRICTED_SESSION_SCOPES`, a write outside `USER$`, and
  `USE ROLE ACCOUNTADMIN`; then `ALTER USER ... UNSET SESSION POLICY`.
- **Re-test the profile skill:** publish the sample skill with
  `cortex skill catalog publish ... --push-to-fqn ... --discoverable false`,
  point `ANALYST_PROFILE` at it, grant the profile to the consuming role, set
  `cortexAgentConnectionName` to the test connection, and look for
  `governed-sql-review loaded`. Move `~/.snowflake/cortex/remote_cache/` copies
  aside between runs, or a cached copy answers.
- **Re-verify docs:** restricted-session-scope, is_agent_activated,
  cortex-code/observability, managed-settings, mdm-policy,
  cross-region-inference, credit-usage-limit, profiles,
  cortex-code-skill-plugin-sharing, cortex-code-desktop/skills, Apple PPPC,
  Microsoft CFA and Endpoint DLP.

## Snowflake Objects

None stay deployed. 02, 03, and 05 create, in SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE:
COCO_AGENT_SCOPE, COCO_AGENT_SESSION_POLICY, CUSTOMER_CONTACTS,
MASK_FROM_AGENTS, the GOVERNED_SQL_REVIEW Cortex Extension, and a COCO_SYNC_<n>
stage from publishing. 01, 04, and 05 create COCO_MANAGED_DEVICE_USERS,
COCO_AUDIT_REVIEWER, COCO_PROFILE_ADMIN, CORTEX_CODE.CONFIG.DEFAULT, and
CORTEX_CODE.CONFIG.ANALYST_PROFILE.

## Gotchas

- Profile skills, 2026-11-30, CLI 1.2.18: a CORTEX_EXTENSION skill pinned to
  VERSION$1 loaded through ANALYST_PROFILE; the same skill as a STAGE source was
  "not found in this session's registry". The negative READ test is not
  conclusive: a user with ACCOUNTADMIN as a secondary role loaded the skill with
  no READ grant (docs: MONITOR CORTEX EXTENSIONS can read files by default).
  Retest with a user that has no admin role.
- Test harness limits found: this Mac's own CoCo policy allows only
  OAUTH_AUTHORIZATION_CODE and EXTERNALBROWSER, so a key-pair test user cannot
  start the CLI; the CLI opens its agent connection from
  ~/.snowflake/connections.toml and ignores --config-file for it; a session
  policy with ALLOWED_SECONDARY_ROLES = () did not change the agent session's
  secondary roles (still ALL). A connection's `role` did not change the agent
  role: the agent got 401 for a profile granted only to that role.
- Publishing needs CREATE CORTEX EXTENSION on the target schema and creates a
  COCO_SYNC_<n> stage there. `effective_version` stayed NULL right after publish.
- Audit: ServerSkillTool_<name> spans carry source_category
  (system/user/agent) and object.version.name; client skills emit
  ToolCall-skill with skill_source_type only (LOCAL, STAGE); the name is in the
  CodingAgent.Step-N tool_selection argument.value.
- Managed-settings skill patterns (bundled/profile/user/project/remote) are
  documented; which pattern a user-installed catalog skill falls under was not
  checked, because the policy file is system-wide and would govern the tester's
  own Desktop.
- Admin RSS, 2026-11-30, CLI 1.2.18 on the test account: with the policy on
  the user, a CoCo agent session had IS_AGENT_ACTIVATED TRUE,
  ACTIVE_RESTRICTED_SESSION_SCOPES `[]`, CREATE TABLE outside USER$ succeeded,
  USE ROLE ACCOUNTADMIN succeeded. Repeated after two minutes. Desktop and
  Snowsight were not tested here; README tells readers to check per client.
  Snowflake documentation states the session-policy RSS applies to
  agent-active sessions "regardless of client"; this dated result does not
  match, so re-test after each CLI upgrade (B19).
- Agent-aware masking worked in that same CLI session (masked value seen).
- RSS YAML: `extend:` must be top-level; under `privilege_scopes` it fails
  with `unknown property 'extend'`.
- CLI `-c` moves the SQL Connection only. Prompts, the server profile, and
  traces follow `cortexAgentConnectionName` in
  `~/.snowflake/cortex/settings.json`. To test on another account, back up
  that file, set the key, run, restore. The model in settings may not exist
  there; pass `-m auto`.
- The DEFAULT profile made the CLI agent refuse a Downloads read, even when
  asked directly. Renaming the profile did not stop the refusal within a few
  minutes; the cause was not isolated, so README makes no claim about it.
- `--allowed-tools` takes `SQL` for the SQL tool; `sql_execute` is rejected.
- Observability: tool names, `is_client_side`, and argument values on
  `CodingAgent.Step-N` spans are VARCHAR JSON text; filter with ILIKE or
  TRY_PARSE_JSON. Docs say trace delivery is best effort.
- TCC attribution (Desktop 2.1.1): agent shell file access is
  `responsible=com.snowflake.coco`. Without PPPC all eight shell routes read
  Downloads; the protected run needs IT to push both profiles.
- Bash deny matches only the first token: `true && dd` ran under `bash(dd:*)`.
- `sql` managed-settings keys are not in the documented Desktop list; README
  presents them as a CLI control.
- CLI `cortex managed-settings disable` is a user-level UAT escape.
- Kept out of README until device-tested: Desktop
  `snowflake.managedControls.disableLocally` and its policy
  `CortexManagedControlsDisableLocally`; `CortexCliEnabled` and
  `CortexDesktopEnabled` are enforcement switches, not client kill switches.
- CFA auto-trusts reputable signed apps; only an audit-mode event 1124 naming
  CoCo proves it would block it.
- detect-secrets flags the base64 blob in `coco-policy.reg`, so the root
  `.pre-commit-config.yaml` excludes that one file from detect-secrets only
  (gitleaks still scans it). A `.secrets.baseline` entry does not work:
  gitleaks then flags its `hashed_secret`. `.reg` comments do not work as
  `pragma: allowlist nextline`.
