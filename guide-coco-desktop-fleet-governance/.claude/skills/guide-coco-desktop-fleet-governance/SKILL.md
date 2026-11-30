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
| `README.md` | Eight-section baseline, bypass table B1-B19 |
| `ELI5.md` | Plain-language version |
| `examples/snowsight/01_access.sql` | Role, limits (commented), DEFAULT profile |
| `examples/snowsight/02_agent_session_scope.sql` | RSS object and session policy |
| `examples/snowsight/03_agent_aware_masking.sql` | Demo table and agent mask |
| `examples/snowsight/04_audit.sql` | Reviewer role, prompt and tool-call audit, credits |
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
- **Re-verify docs:** restricted-session-scope, is_agent_activated,
  cortex-code/observability, managed-settings, mdm-policy,
  cross-region-inference, credit-usage-limit, profiles, Apple PPPC,
  Microsoft CFA and Endpoint DLP.

## Snowflake Objects

None stay deployed. 02 and 03 create, in SNOWFLAKE_EXAMPLE.COCO_FLEET_GOVERNANCE:
COCO_AGENT_SCOPE, COCO_AGENT_SESSION_POLICY, CUSTOMER_CONTACTS,
MASK_FROM_AGENTS. 01 and 04 create COCO_MANAGED_DEVICE_USERS,
COCO_AUDIT_REVIEWER, and CORTEX_CODE.CONFIG.DEFAULT.

## Gotchas

- Admin RSS, 2026-11-30, CLI 1.2.18 on the test account: with the policy on
  the user, a CoCo agent session had IS_AGENT_ACTIVATED TRUE,
  ACTIVE_RESTRICTED_SESSION_SCOPES `[]`, CREATE TABLE outside USER$ succeeded,
  USE ROLE ACCOUNTADMIN succeeded. Repeated after two minutes. Desktop and
  Snowsight were not tested here; README tells readers to check per client.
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
