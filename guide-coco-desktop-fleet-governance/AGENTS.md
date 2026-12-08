<!-- Global rules (data integrity, SQL standards, security) apply automatically
     via ~/.claude/CLAUDE.md and ~/.claude/rules/. Do not duplicate them here. -->

# CoCo Desktop Fleet Governance Guide

Pair-programmed by SE Community + Cortex Code

## Architecture

README answers the question behind "can I stop CoCo reading Downloads?":
how to roll CoCo out to managed laptops without losing control. Eight
sections: access, Snowflake-side ceiling (RSS, agent-aware masking,
read-only SQL), CoCo policy via MDM, profiles and governed skills (3b), data
flow, laptop files (macOS PPPC,
Windows), tamper resistance, proof (observability audit, red-team), and a
bypass table. `examples/snowsight/` is numbered SQL; `examples/macos` and
`examples/windows` are MDM artifacts; `examples/skills` holds the sample
governed skill; `tests/` holds the macOS red-team
script and unit tests.

## Snowflake Environment

No objects stay deployed. Run SQL only on a dedicated test account, never a
production or internal account, via `snow sql -c <test_connection>`. `99_teardown.sql` removes the demo
objects. The CoCo CLI's Agent Connection (`cortexAgentConnectionName`)
decides where prompts, profiles, and traces go; `-c` only moves SQL.

## Conventions

- Claims come from Snowflake, Apple, or Microsoft documentation, or from a
  probe recorded in the SKILL Gotchas, with the date and client version.
- Settings read from app internals stay out of README until a test passes.
- Windows content is vendor configuration; no Windows device test exists.
- Every bypass row names the control it defeats and the mitigation.
- README owns the dates; ELI5 mirrors them.

## Key Commands

```bash
python3 -m unittest discover -s guide-coco-desktop-fleet-governance/tests -v
plutil -lint guide-coco-desktop-fleet-governance/examples/macos/*.mobileconfig
cortex managed-settings encode guide-coco-desktop-fleet-governance/examples/managed-settings.json
snow sql -c <test_connection> -f guide-coco-desktop-fleet-governance/examples/snowsight/02_agent_session_scope.sql
bash guide-coco-desktop-fleet-governance/tests/redteam-macos.sh   # inside the CoCo Desktop agent
python3 .github/scripts/expire-projects.py --check
```

Read `.claude/skills/guide-coco-desktop-fleet-governance/SKILL.md` before extending.
