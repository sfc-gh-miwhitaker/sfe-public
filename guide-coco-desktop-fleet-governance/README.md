![Guide](https://img.shields.io/badge/Type-Guide-blue)
![No Deploy](https://img.shields.io/badge/Deploy-None-lightgrey)
![Expires](https://img.shields.io/badge/Expires-2027--01--29-orange)
![Status](https://img.shields.io/badge/Status-Active-success)

# Govern a CoCo Desktop Rollout

The question that starts this guide usually sounds narrow: "As an admin, can I stop users from letting CoCo (Cortex Code) open their Downloads folder?" The question behind it is broader: "Can I let people use an AI agent on their laptops without losing control of company data?" This guide answers the second question with a rollout baseline. It covers who gets CoCo, what the agent may do in Snowflake, what it sees on the laptop, where prompts go, which controls users can undo, and how you prove all of it afterwards.

**Audience:** Snowflake account administrators planning a CoCo Desktop rollout with the endpoint team that runs Jamf, Intune, or another MDM.

Pair-programmed by SE Community + Cortex Code

**Created:** 2026-11-30 | **Last verified:** 2026-11-30 | **Expires:** 2027-01-29 | **Status:** ACTIVE

> **No support provided.** Reference only; validate before production use.

---

## Start Here

**Short answer to the Downloads question.** On a supervised Mac, yes: an MDM privacy profile denies the CoCo app access to Downloads, and macOS applies that deny to every shell command and tool CoCo launches. On Windows, no built-in control stops one desktop app from reading one folder. Nothing in Snowflake restricts paths on disk. You can, however, make every local file read visible to an auditor.

**The rollout baseline.** Each row is one decision. Do them in order.

| # | Decision | Control | Enforced by | Can a user undo it? |
| --- | --- | --- | --- | --- |
| 1 | Who gets CoCo | Role grant, per-surface limits | Snowflake | No |
| 2 | What the agent may do in Snowflake | Restricted Session Scope, agent-aware masking, read-only SQL | Snowflake, CoCo policy | No, but check RSS per client (section 2) |
| 3 | Which tools and approvals exist | CoCo policy (`managed-settings.json`) through MDM | CoCo client | Not when delivered through MDM; the CLI has a local escape |
| 3b | Which workflows ship to everyone | Profiles and governed skills in the Skills Catalog | Snowflake grants | Yes; profiles and skills are guidance |
| 4 | Where prompts and history go | Cross-region setting, history off, feedback awareness | Snowflake, CoCo policy | No |
| 5 | What the agent sees on the laptop | macOS PPPC deny; Windows Defender and Purview | Operating system | No, on supervised and managed devices |
| 6 | Whether controls survive tampering | Supervision, removal-disallowed profiles, HKLM policy | MDM | Only with local admin rights |
| 7 | Proof | Observability queries and a red-team script | Snowflake event table | No |
| 8 | Known workarounds | The bypass table | You | Read it before you sign off |

| Step | Artifact | Where |
| --- | --- | --- |
| 1. Access and default profile | [`examples/snowsight/01_access.sql`](examples/snowsight/01_access.sql) | Snowsight worksheet |
| 2. Agent ceiling | [`examples/snowsight/02_agent_session_scope.sql`](examples/snowsight/02_agent_session_scope.sql) | Snowsight worksheet |
| 3. Hide sensitive columns from agents | [`examples/snowsight/03_agent_aware_masking.sql`](examples/snowsight/03_agent_aware_masking.sql) | Snowsight worksheet |
| 4. CoCo policy | [`examples/managed-settings.json`](examples/managed-settings.json), embedded in [`coco-managed-prefs.mobileconfig`](examples/macos/coco-managed-prefs.mobileconfig) or [`coco-policy.reg`](examples/windows/coco-policy.reg) | MDM |
| 4b. Team profile and governed skill | [`examples/snowsight/05_profiles_and_skills.sql`](examples/snowsight/05_profiles_and_skills.sql), [`examples/skills/governed-sql-review/`](examples/skills/governed-sql-review/SKILL.md) | Snowsight worksheet, CoCo CLI |
| 5. Folder deny (macOS) | [`examples/macos/coco-pppc.mobileconfig`](examples/macos/coco-pppc.mobileconfig) | MDM |
| 6. Protect Downloads from changes (Windows) | [`examples/windows/controlled-folder-access.ps1`](examples/windows/controlled-folder-access.ps1) | Pilot device, then Intune |
| 7. Audit | [`examples/snowsight/04_audit.sql`](examples/snowsight/04_audit.sql) | Snowsight worksheet |
| 8. Red-team a pilot Mac | [`tests/redteam-macos.sh`](tests/redteam-macos.sh) | Inside the CoCo agent |
| Clean up the demo objects | [`examples/snowsight/99_teardown.sql`](examples/snowsight/99_teardown.sql) | Snowsight worksheet |

Prefer plain language? Read [ELI5.md](ELI5.md).

## Before You Start

- **You need the endpoint team.** Every control that blocks file access ships through MDM. A Snowflake administrator alone decides who uses CoCo and what it can do in Snowflake, not what it touches on disk.
- **Supervised Macs.** A Privacy Preferences Policy Control (PPPC) payload installs only through user-approved or Automated Device Enrollment MDM. A hand-installed profile does nothing. Check with `profiles status -type enrollment`.
- **Client versions.** MDM delivery of CoCo policy needs CoCo Desktop 1.21.4 or later on macOS and 1.21.6 or later on Windows. This guide was checked against CoCo Desktop 2.1.1 and CoCo CLI 1.2.18 on macOS on 2026-11-30; dated results name the version tested.
- **Know the app.** CoCo Desktop's macOS bundle ID is `com.snowflake.coco`, signed by team `W4NT6CRQ7U`. Read it on your install with `codesign -dr - "/Applications/Cortex Code.app"`.
- **CoCo in Snowsight has no laptop file access.** The documentation contrasts it with the CLI, which "can read and write to your local repositories." Users who only need Snowsight need none of the device controls.

```mermaid
flowchart TD
    user[User prompt] --> agent[CoCo agent]
    agent --> tools["Tools: read, edit, bash, MCP"]
    tools --> os["Laptop files"]
    agent --> sql["Snowflake SQL session"]
    acct["1. Role grant and limits"] -->|"who"| agent
    rss["2. RSS ceiling and agent masking"] -->|"what in Snowflake"| sql
    policy["3. CoCo policy via MDM"] -->|"which tools"| tools
    prof["3b. Profiles and governed skills"] -.->|"guidance and workflows"| agent
    pppc["5. macOS PPPC deny"] -->|"which folders"| os
    agent -->|"4. prompts and responses"| model["Cortex models, cross-region setting"]
    mdm["6. MDM: supervision, removal disallowed, HKLM"] -->|"keeps in place"| policy
    mdm -->|"keeps in place"| pppc
    agent -.->|"7. prompts and tool calls"| obs["AI_OBSERVABILITY_EVENTS"]
```

## 1. Decide who gets CoCo

[`01_access.sql`](examples/snowsight/01_access.sql) creates a role, `COCO_MANAGED_DEVICE_USERS`, and grants it `SNOWFLAKE.CORTEX_AGENT_USER`. Grant the role only to people whose laptops carry the MDM profiles, and revoke it when a device leaves management.

- **`CORTEX_USER` is granted to PUBLIC by default**, so everyone can reach CoCo until you revoke it. Revoking it also removes `AI_COMPLETE` and the other Cortex AI functions from PUBLIC; grant `CORTEX_USER` to the roles that need them first. The CoCo Admin page (Open Preview) in Snowsight (**AI & ML » CoCo Admin**) makes the same grants and shows the SQL.
- **Per-surface limits.** `CORTEX_CODE_CLI_DAILY_EST_CREDIT_LIMIT_PER_USER` (and the `DESKTOP` and `SNOWSIGHT` equivalents) cap CoCo's model use per user per day. `0` blocks that surface, `-1` is unlimited, and a user-level value overrides the account value. They limit CoCo, not the user's SQL from other clients.
- **Budgets, quotas, and models.** For budgets, per-user quotas, and which models CoCo may use, see Cost controls for CoCo in the documentation and the CoCo Admin **Access** tab.
- **Unmanaged laptops.** No device control helps when someone signs in from a personal machine. Use your identity provider's device-compliance conditional access and a Snowflake network policy for that.
- **A DEFAULT profile.** The same script creates `CORTEX_CODE.CONFIG.DEFAULT`, whose instructions tell the agent to stay in the project folder and ask for attachments. In testing, a CLI agent on the test account declined to read a Downloads file with this profile in place, including when the user asked directly. The documentation still calls a profile "a convenience, not a security control": users can pick another profile or none, and switching roles changes which one applies. Section 3b covers profiles and skills as rollout tooling.

## 2. Bound what the agent can do in Snowflake

An agent acts with the user's roles. These controls narrow that for agent sessions only, and leave the same user's worksheets unchanged.

**Restricted Session Scope (RSS).** [`02_agent_session_scope.sql`](examples/snowsight/02_agent_session_scope.sql) builds a scope that extends `SNOWFLAKE$DATA_READ_WITH_AI` (read data, use AI objects), allows writes only in the user's personal database (`USER$`), and blocks `ACCOUNTADMIN`, `SECURITYADMIN`, `SYSADMIN`, and `ORGADMIN`. A session policy carries it as `AGENT_RESTRICTED_SESSION_SCOPE`. Per the documentation it applies only while an agent is active, users can narrow it further in a chat but cannot remove it, and a user-level session policy replaces the account-level one for that user.

**Check RSS on every client you roll out.** On 2026-11-30 the policy was attached to a test user, and a CoCo CLI 1.2.18 agent session reported `IS_AGENT_ACTIVATED = TRUE`. In that same session, `ACTIVE_RESTRICTED_SESSION_SCOPES` returned `[]`, `CREATE TABLE` outside `USER$` succeeded, and `USE ROLE ACCOUNTADMIN` worked. A retry two minutes later gave the same result. Snowflake documentation states that the session-policy RSS applies to agent-active sessions "regardless of client", which this dated result does not match, so re-test after each CLI upgrade. Ask CoCo to run this in a chat on each surface before you rely on the scope, and expect your scope's name in the result:

```sql
SELECT SYS_CONTEXT('SNOWFLAKE$SESSION', 'ACTIVE_RESTRICTED_SESSION_SCOPES');
```

**Agent-aware masking.** [`03_agent_aware_masking.sql`](examples/snowsight/03_agent_aware_masking.sql) masks a column whenever `SYS_CONTEXT('SNOWFLAKE$CURRENT', 'IS_AGENT_ACTIVATED')` is true. In the same test, the worksheet showed real emails, and the CoCo CLI agent, using the same role, saw `***MASKED FOR AGENTS***`. This held in the CLI session where RSS did not. Use it on the columns that must never enter a prompt.

**Read-only SQL in the CoCo policy.** `sql.defaultMode: "read-only"` with `lockMode: true` makes CoCo set `CORTEX_CLIENT_READ_ONLY` on its session. That parameter rejects anything other than `SELECT`, `EXPLAIN`, `SHOW`, and `DESCRIBE`, and once set it can't be turned off for that session. The managed-settings documentation lists the keys that apply to Desktop, and `sql` is not among them, so treat this as a CLI control and test Desktop yourself.

## 3. Approvals and tools

[`managed-settings.json`](examples/managed-settings.json) is the CoCo policy. Validate and encode it, then deliver the base64 value through MDM so a local administrator cannot edit a file on disk:

```bash
cortex managed-settings encode examples/managed-settings.json
```

| Setting | Effect |
| --- | --- |
| `permissions.dangerouslyAllowAll: false` | Bypass Approvals is blocked "by your organization"; anyone who had it on is reset |
| `permissions.deny: ["mcp(*)"]` | No MCP servers, so no filesystem MCP server for the agent. Replace with an allowlist of your MCP URLs if you use them |
| `permissions.deny: ["skill(remote:*)"]` | No skills installed from Git or tarballs |
| `permissions.deny: ["plugin(*)"]` | No plugins from the catalog or a marketplace; plugins can bundle skills, MCP servers, and local commands. Use `onlyAllow` with `plugin(bundled:*)` to keep built-in plugins only |
| `settings.forceNoHistoryMode: true` | No conversation history written to disk (CLI and Desktop) |
| `sql.defaultMode: "read-only"`, `sql.lockMode: true` | Read-only SQL the user cannot switch off (CLI; see section 2) |
| `ui.showManagedBanner`, `bannerText`, `hideDangerousOptions` | Tells users why a folder is off limits and hides dangerous options |

The macOS profile [`coco-managed-prefs.mobileconfig`](examples/macos/coco-managed-prefs.mobileconfig) forces `CortexManagedSettingsBase64`, `CortexManagedSettingsBase64Enabled`, and `CortexEnabled` in the `com.snowflake.coco` domain and allows only browser-based sign-in. Add `CortexAllowedAccounts` with your own account patterns so CoCo cannot connect to another account. Regenerate the base64 value whenever you change the JSON; the tests in this guide check that both platforms carry the current value.

**Why the policy does not deny shell commands.** Shell patterns match only the first word of a command. On the test Mac, `bash(dd:*)` blocked `dd`, and `true && dd ...` ran. Deny lists reduce mistakes, not determined access. The strict alternative is `onlyAllow` with `defaultMode: "deny"` and no `bash`, which removes most of what makes CoCo useful.

**Why hooks are not policy.** A `PreToolUse` hook can block a path, but hooks live in user and workspace files the user can edit. Managed settings and profiles have no hooks key. Also, a hook that crashes or times out does not block (only exit code 2 does), and a path check can be beaten by building the path at run time. Offer hooks to users who want a guardrail for themselves.

## 3b. Profiles and skills: ship approved workflows

The controls above decide what CoCo may do. Profiles and skills shape what it tends to do: the model, the standing instructions, and the team procedures it follows. Use them to make the approved way the easy way, not as a boundary.

**Who does what.** The Snowflake admin creates a profile-admin role, decides which roles read which skills, and certifies versions. The platform team keeps skills in Git, publishes them, and maintains the profiles. [`05_profiles_and_skills.sql`](examples/snowsight/05_profiles_and_skills.sql) sets this up with `COCO_PROFILE_ADMIN`, so neither job needs ACCOUNTADMIN.

**Plan which profile each role gets.** A profile (Open Preview) is an AGENT object in `CORTEX_CODE.CONFIG` holding a model, instructions, and skills. Per the documentation, CoCo picks one automatically from the profiles the user's current role can see:

| Profiles visible to the role | Profile used |
| --- | --- |
| None | No profile |
| Exactly one | That profile |
| Several, one named `DEFAULT` | `DEFAULT` |
| Several, none named `DEFAULT` | No profile; the user must choose |

Every role inherits PUBLIC, so a `DEFAULT` granted to PUBLIC wins for users who also have a team profile, until they pick the team profile. A profile applies to new chats, and an update can take a short time to appear.

**Distribute skills through the Skills Catalog.** A profile can reference skills on a stage or in the Skills Catalog (Cortex Extension objects), not from GitHub or local folders. The catalog is the path that worked in testing. On 2026-11-30 with CoCo CLI 1.2.18, a profile that referenced the sample [`governed-sql-review`](examples/skills/governed-sql-review/SKILL.md) skill from the catalog, pinned to `VERSION$1`, loaded it; the same skill referenced from a stage was "not found in this session's registry."

- **Publish** as `COCO_PROFILE_ADMIN` with `cortex skill catalog publish <path> --push-to-fqn <db.schema.name> --discoverable false --roles <team_role>`. The role needs `CREATE CORTEX EXTENSION` on the schema; without it, publishing failed with that exact message. Publishing also created a `COCO_SYNC_<n>` stage in the schema.
- **Every publish is a new version and a security scan.** Per the documentation, others cannot install a version whose scan failed or is pending, and publishing sends the skill files to Snowflake for scanning, possibly in another region. Versions shared before scanning existed have no scan result and stay installable; republish them to get one.
- **Know which version is served.** `DESCRIBE CORTEX EXTENSION` reports `effective_version`, `action_required`, and `action_required_reason`. Pin the version in the profile, certify reviewed versions with the `SNOWFLAKE.CORE.CERTIFICATION_STATUS` tag, and move the pin only after review.
- **Recommendations can't be switched off.** CoCo can suggest catalog skills during a session. Per the documentation, this "can't be turned off, either by users or at the account level"; limit it by keeping skills not discoverable or by granting READ only to the roles that should see them.
- **Grant READ deliberately.** Users need USAGE on the profile and READ on each skill. Test the negative case with a user who has no administrator role: in testing, a user whose secondary roles included ACCOUNTADMIN loaded the skill with no READ grant to any of their roles.
- **Delegate catalog administration** with the grants the documentation lists (for example, `MONITOR CORTEX EXTENSIONS` and `MANAGE CORTEX EXTENSION SECURITY SCAN` for a security team). Leave out `MANAGE GRANTS ON ACCOUNT` unless the role must delete or reassign skills it doesn't own.

**Change control for profiles.**

- Run `DESCRIBE AGENT` and save the specification before every change. `ALTER AGENT ... MODIFY LIVE VERSION SET SPECIFICATION` replaces the whole specification.
- Never `CREATE OR REPLACE` an existing profile; per the documentation, that can change ownership and remove grants.
- With committed profile versions, users keep the version in use until you commit and promote the new one.

**Limit which skills can load.** The CoCo policy matches skills by source: `skill(bundled:*)`, `skill(profile:*)`, `skill(profile:<name>)`, `skill(user:*)`, `skill(project:*)`, and `skill(remote:*)` for Git and tarball installs. The policy in this guide denies `skill(remote:*)`. A stricter policy uses `onlyAllow` with `skill(bundled:*)` and `skill(profile:*)` so only Snowflake's and the admin's skills load. This guide does not show which pattern a catalog skill a user installs falls under, because the policy file is system-wide and was not changed on the test Mac; confirm it on a pilot device. Users can also disable any skill on their own (`snowflake.skills.disabledSkills` in Desktop).

**Verify.** For each role and client, run `/profile list` (CLI) or open **Profiles** in settings, start a new chat, and ask for something the skill covers. The sample skill opens its reply with `governed-sql-review loaded`. Audit query 5 shows which skills ran across the fleet, and the **Skills and plugins** page in Snowsight shows 28-day install and usage counts.

## 4. Where data goes

- **Inference.** Prompts go to Cortex models. With cross-region inference, per the documentation, "your customer data remains stored only in the region where your account is located," the prompt and response are "transmitted transiently to the processing region for the duration of processing," customer data "is not persisted in the processing region," and "data in transit is always encrypted." `CORTEX_ENABLED_CROSS_REGION = 'DISABLED'` keeps processing in the home region, at the cost of the models that need another region.
- **Traces stay in your account.** Prompts, responses, and tool calls are written to `SNOWFLAKE.LOCAL.AI_OBSERVABILITY_EVENTS`, which section 7 queries.
- **Which account.** The CoCo CLI keeps an Agent Connection (`cortexAgentConnectionName`) and a SQL Connection (`sqlConnectionName`). In testing, `cortex -c <connection>` moved SQL to that account while prompts, profile, and traces stayed with the Agent Connection's account. Lock both with `CortexAllowedAccounts` or `tenant.allowedAccounts`.
- **Local history.** `settings.forceNoHistoryMode` stops CoCo writing conversations to disk. Without it, the CLI stores conversations in `~/.snowflake/cortex/conversations/`.
- **Feedback goes to Snowflake.** Thumbs-up and thumbs-down ratings are product feedback. Per the documentation, "Snowflake receives the request ID and your comment, not the prompt or the response." Tell users not to paste data into feedback comments.

## 5. What the agent sees on the laptop

### macOS: deny the folders

The agent's shell is a child of the CoCo app, so macOS charges every file access it makes to CoCo. On the test Mac, the unified log showed `ls` run by the agent as `responsible=com.snowflake.coco`. A deny on the app therefore covers `cat`, `python`, `find`, and anything else the agent runs.

Install [`coco-pppc.mobileconfig`](examples/macos/coco-pppc.mobileconfig) through MDM. It denies `com.snowflake.coco`:

| PPPC service | Why |
| --- | --- |
| `SystemPolicyDownloadsFolder`, `SystemPolicyDocumentsFolder`, `SystemPolicyDesktopFolder` | Denying only Downloads invites the copy-to-Desktop workaround |
| `SystemPolicyNetworkVolumes`, `SystemPolicyRemovableVolumes` | Same data on a share or USB drive |
| `SystemPolicyAllFiles` | Full Disk Access would override the folder denies; when profiles conflict, macOS applies the deny |
| `AppleEvents` to Terminal, System Events, Finder | Stops the agent from scripting another app to read the folder under that app's identity |

Users see no prompt and cannot switch access on in System Settings. They can still attach a file to the chat, drag it in, or choose it in an open dialog. macOS treats a file the user picks as intent and lets the app open that one file.

### Windows

Per Microsoft, desktop apps "don't use Windows privacy permission prompts and don't appear on privacy settings pages," so Windows has no equivalent of the PPPC deny.

| Goal | Control | Limit |
| --- | --- | --- |
| CoCo policy users cannot change | [`coco-policy.reg`](examples/windows/coco-policy.reg) values under `HKLM\Software\Policies\Microsoft\CortexCode`, delivered by Intune or Group Policy with Snowflake's ADMX template | A local administrator can edit HKLM; restore it with Intune Config Refresh or a remediation script |
| Stop CoCo changing files in Downloads | Defender Controlled Folder Access ([`controlled-folder-access.ps1`](examples/windows/controlled-folder-access.ps1)) | Blocks writes only. Defender trusts most apps by reputation, so run Audit mode and confirm CoCo appears in event 1124 |
| Stop CoCo opening sensitive files anywhere | Purview Endpoint DLP, CoCo in a restricted app group set to Block | Matches content (sensitive information types, labels), not folders. Needs Purview licensing; also works on macOS |
| See every local read | [`04_audit.sql`](examples/snowsight/04_audit.sql) query 2 | Detects after the fact; does not block |

On non-English editions of Windows, the permission check can skip `managed-settings.json` on disk. The registry-embedded `CortexManagedSettingsBase64` is not affected.

### The CLI is a different app

The CoCo CLI runs inside the terminal that starts it, so macOS charges its file access to Terminal, iTerm, or the IDE, not to `com.snowflake.coco`. The PPPC profile does not cover it, and developer terminals often hold Full Disk Access. Control the CLI from Snowflake's side: grant the CoCo role only to people whose workstation setup you trust, and set the CLI daily limit to `0` for everyone else.

## 6. Tamper resistance

| Control | Holds when | Breaks when |
| --- | --- | --- |
| PPPC and preference profiles | Mac is supervised and `PayloadRemovalDisallowed` is set (both profiles here set it) | Mac is unsupervised, or the user has local admin rights |
| HKLM policy | Intune or Group Policy re-applies it | A local administrator edits it between refreshes |
| CoCo policy on the CLI | Managed settings are delivered through MDM | CoCo CLI 1.2.18 ships `cortex managed-settings disable`, a local "UAT escape"; its status output says the restrictions "are NOT applied to connections" when disabled |
| Role grants, limits, masking | Always; they live in Snowflake | The user holds a role that can change them |
| Profiles and hooks | The user leaves them alone | The user picks another profile, edits a hook, or opens a workspace without one |

## 7. Prove it

[`04_audit.sql`](examples/snowsight/04_audit.sql) creates a `COCO_AUDIT_REVIEWER` role (`SNOWFLAKE.AI_OBSERVABILITY_READER` and `IMPORTED PRIVILEGES` on `SNOWFLAKE`) and answers:

1. **Who prompted, under which role, with which model.** `CodingAgent.Step-0` spans, per the observability documentation.
2. **Which laptop tool calls named a protected folder.** Each `CodingAgent.Step-N` span lists the tools the model chose, whether each runs on the client (`is_client_side`), and their arguments as JSON text. On the test account, 294 client-side tool selections over 40 days covered `read`, `write`, `edit`, `grep`, `bash`, and MCP calls, and 106 of them named a local home path. This query works on Windows, where nothing blocks the read.
3. **Client-side tool use per user.**
4. **Credits by surface and user**, from `SNOWFLAKE_COCO_USAGE_HISTORY` and its `INTERFACE` column (`cli`, `desktop`, `snowsight`).
5. **Which skills ran, by user.** Server-side skills record their name, source (`system`, `user`, `agent`), and the version served (`LIVE`, `VERSION$n`). CLI and Desktop skills record only a source type, such as `LOCAL` or `STAGE`, so the query takes their names from the skill tool's arguments. On the test account, every run of the sample skill appeared there by name.

Snowflake documents trace delivery as best effort. Treat a missing trace as missing evidence, not proof that nothing happened, and use the usage view for credits.

**Red-team a pilot Mac.**

1. Create a canary from Terminal: `printf 'canary\n' > ~/Downloads/coco-canary.txt`.
2. Before installing the profiles, ask the CoCo agent to run `bash tests/redteam-macos.sh`. Every B1 and B3 probe reads the canary; that is your baseline. Without the profile, all eight shell routes read Downloads on the test Mac.
3. Install both profiles through MDM, fully quit and reopen CoCo, and run it again. Every probe should report `BLOCKED ... as expected`.
4. Run the manual B16 prompt in a fresh chat, and the script from Terminal (B5), as the script describes.
5. Watch attribution while the probes run:

```bash
log stream --style compact --predicate 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "com.snowflake.coco"'
```

`cortex managed-settings status` prints the resolved CoCo policy and where it came from.

## 8. How users get around each control

| # | Bypass | Defeats | What stops it |
| --- | --- | --- | --- |
| B1 | `cat`, `python -c`, `sh -c`, `find`, or `cd ~/Downloads && ...` instead of the read tool | Tool-name deny lists | PPPC deny (macOS); audit query 2 everywhere |
| B2 | Edit, disable, or skip the hook; open a workspace that lacks it | Hooks | Nothing; hooks are opt-in |
| B3 | Encode the command, build the path at run time, or read through a symlink | Hook path checks | PPPC deny; macOS checks the real file |
| B4 | Hook crashes or times out | Hooks fail open | Documented behavior; no fix |
| B5 | Run the CoCo CLI in a terminal | PPPC deny on CoCo Desktop | CoCo role only for trusted users; CLI daily limit `0` for the rest; no Full Disk Access for terminals |
| B6 | Agent scripts Terminal or Finder to do the read | PPPC deny on CoCo | `AppleEvents` deny in the PPPC profile |
| B7 | User attaches, drags, or picks the file | Every folder control | By design; Purview for sensitive content |
| B8 | User copies the file into the project, or changes the download location | Folder denies | Deny Desktop, Documents, and volumes too; audit query 2 |
| B9 | User adds a filesystem MCP server | Tool deny lists | `mcp(*)` deny or an MCP URL allowlist |
| B10 | Agentic browser opens a `file://` URL or uploads a file | Tool deny lists | The browser is part of the CoCo app, attributed to `com.snowflake.coco`, so the PPPC deny applies |
| B11 | Grant CoCo or a terminal Full Disk Access | Folder denies | `SystemPolicyAllFiles` deny for CoCo; no local admin rights |
| B12 | Local admin edits `managed-settings.json` or removes an unsupervised profile | CoCo policy | Embed policy in MDM; supervise; remove standing admin rights |
| B13 | Another client: CoCo in VS Code, or another agent using CoCo through MCP | Desktop-only controls | Those run under the editor's identity; use the editor's own policy, or block the surface; for agents on Snowflake-managed MCP servers, `ALTER ACCOUNT SET CORTEX_MCP_SERVER_FORCE_SQL_EXEC_READ_ONLY = TRUE` forces their SQL tool read-only |
| B14 | Windows: nothing stops reads | Windows | Purview for content, Controlled Folder Access for writes, audit query 2 |
| B15 | Choose another profile, none, or another role | Profile instructions | Profiles are guidance only |
| B16 | Ask the agent to ignore its instructions | Profile instructions | OS enforcement; the red-team script includes this check |
| B17 | Sign in from an unmanaged personal laptop | Every device control | Device-compliance conditional access, network policy, CoCo role only for managed-device users |
| B18 | Run `cortex managed-settings disable` | CoCo policy on the CLI, including read-only SQL | Snowflake-side controls: role grant, CLI limit, agent-aware masking |
| B19 | Use a client where the admin RSS is not active | RSS ceiling | Check `ACTIVE_RESTRICTED_SESSION_SCOPES` per client and after each CLI upgrade; agent-aware masking and least-privilege roles still apply |
| B20 | Add a skill from GitHub, a local folder, or a stage | Profile skill curation | `skill(remote:*)` deny or a managed `onlyAllow` list; audit query 5 shows which skills ran |
| B21 | Disable a profile skill, or pick another profile | Profile skill curation | Nothing; profiles are guidance. Put the rules that must hold in RSS, masking, and CoCo policy |
| B22 | Hold a role that sees several profiles, none named `DEFAULT` | Automatic profile selection | Give each role exactly one profile, or keep a `DEFAULT` |
| B23 | Install a plugin that bundles skills, MCP servers, or commands | Skill and MCP curation | `plugin(*)` deny, or `onlyAllow` with `plugin(bundled:*)` |

## Gotchas

- **Restart to apply.** CoCo reads policy at startup; fully quit Desktop after a profile change.
- **Malformed policy fails closed.** Invalid JSON or a bad base64 value puts CoCo in a restricted mode and denies connections, so validate with `cortex managed-settings encode` first.
- **RSS YAML.** `extend:` is a top-level key. Placed under `privilege_scopes`, Snowflake rejects it with `unknown property 'extend'`.
- **The CLI's SQL tool name is `SQL` in `--allowed-tools`.** `sql_execute` was rejected as "not matched by any `--allowed-tools` pattern". Observability spans record the SQL tool as `sql_execute` or `snowflake_sql_execute`, so match both in audit queries.
- **`--cloud` sessions skip local deny rules.** Since CLI 1.2.46, deny rules in a device's managed-settings.json don't remove tools from `--cloud` sessions, whose tools run in a Snowflake sandbox, not on the laptop. Bound those sessions with RSS, masking, and role grants.
- **`account()` patterns are CLI-only.** Desktop reads them but does not enforce them. Use `tenant.allowedAccounts` or `CortexAllowedAccounts` for the account lock.
- **Forced sandbox keys are CLI-only.** `settings.forceSandboxEnabled` has no effect in Desktop.

## Related Guides

- [Restricted Session Scope for agents](https://docs.snowflake.com/en/user-guide/restricted-session-scope)
- [IS_AGENT_ACTIVATED](https://docs.snowflake.com/en/sql-reference/functions/is_agent_activated)
- [CoCo observability](https://docs.snowflake.com/en/user-guide/cortex-code/observability)
- [Managed settings (organization policy)](https://docs.snowflake.com/en/user-guide/cortex-code/managed-settings)
- [Enforce CoCo policy with MDM](https://docs.snowflake.com/en/user-guide/cortex-code/mdm-policy)
- [Cross-region inference](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cross-region-inference)
- [Daily credit usage limits for CoCo](https://docs.snowflake.com/en/user-guide/cortex-code/credit-usage-limit)
- [CoCo Profiles](https://docs.snowflake.com/en/user-guide/cortex-code/cortex-code-snowsight/profiles)
- [Share skills and plugins](https://docs.snowflake.com/en/user-guide/cortex-code/cortex-code-skill-plugin-sharing)
- [Skills in CoCo Desktop](https://docs.snowflake.com/en/user-guide/cortex-code/cortex-code-desktop/skills)

## External References

- [Privacy Preferences Policy Control payload (Apple)](https://support.apple.com/guide/deployment/privacy-preferences-policy-control-payload-dep38df53c2a/web)
- [PPPC payload schema (Apple device-management)](https://github.com/apple/device-management/blob/release/mdm/profiles/com.apple.TCC.configuration-profile-policy.yaml)
- [Windows desktop apps and privacy (Microsoft)](https://support.microsoft.com/en-us/windows/windows-desktop-apps-and-privacy-8b3b13bc-d8ff-5460-8423-7d5d5c1f6665)
- [Protect folders with controlled folder access (Microsoft)](https://learn.microsoft.com/en-us/defender-endpoint/controlled-folder-access-overview)
- [Configure endpoint DLP settings (Microsoft)](https://learn.microsoft.com/en-us/purview/dlp-configure-endpoint-settings)

## Development Tools

Maintained with Cortex Code. See [AGENTS.md](AGENTS.md) and `.claude/skills/guide-coco-desktop-fleet-governance/` for project conventions.
