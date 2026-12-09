<!-- Global rules (data integrity, SQL standards, security) apply automatically
     via ~/.claude/CLAUDE.md and ~/.claude/rules/. Do not duplicate them here. -->

# Secure Data Sharing Franchise Guide

Pair-programmed by SE Community + Cortex Code

## Architecture

README teaches Secure Data Sharing through a franchisor (HQ, provider) to
franchisee (consumer) story in 10 sections, each with a Mermaid diagram.
`diagrams/franchise-sharing-board.html` is a self-contained 10-panel teaching
board (inline SVG, no libraries, no network) mirroring those sections.
`sql/walkthrough.sql` builds the HQ side in one account; `sql/teardown.sql`
removes it.

## Snowflake Environment

Use a dedicated test account, never a production or internal account.
Objects: warehouse SFE_SDS_FRANCHISE_WH, database SFE_FRANCHISE_HQ (schemas
PRIVATE and SHARED, database roles OPS_READER and FINANCE_READER), share
SFE_FRANCHISE_SHARE with no consumer accounts.

## Conventions

- The brand ("Sunny Side Diner Co.") and all data are invented. Never name a
  real company.
- Board panels and README sections stay in the same order with the same claims.
- Every product claim traces to docs.snowflake.com.
- README owns the review date; ELI5 and the board mirror it.

## Key Commands

```bash
python3 -m unittest discover -s guide-secure-data-sharing-franchise/tests -v
snow sql -c <test_connection> -f guide-secure-data-sharing-franchise/sql/walkthrough.sql
python3 .github/scripts/expire-projects.py --check
```

Read `.claude/skills/guide-secure-data-sharing-franchise/SKILL.md` before extending.
