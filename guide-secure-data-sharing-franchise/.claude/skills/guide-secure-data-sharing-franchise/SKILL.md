---
name: guide-secure-data-sharing-franchise
description: "Maintain the diagram-first Secure Data Sharing guide built on a franchisor to franchisee metaphor: shares, secure views, CURRENT_ACCOUNT entitlement filtering, database roles, reverse shares, reader accounts, private listings, cost, and the teaching board."
---

# Secure Data Sharing Franchise Guide

Pair-programmed by SE Community + Cortex Code

## Purpose

Teach Secure Data Sharing to multi-unit businesses with one picture: HQ keeps
one copy of the data, each franchisee reads a live, filtered slice from their
own account.

## Architecture

SFE_FRANCHISE_HQ.PRIVATE (STORES, DAILY_SALES, ROYALTY_STATEMENTS,
FRANCHISEE_ENTITLEMENTS) -> SFE_FRANCHISE_HQ.SHARED secure views joined to the
entitlement table on CURRENT_ACCOUNT() (HQ row is '*') -> database roles
OPS_READER (stores, sales) and FINANCE_READER (royalties) -> share
SFE_FRANCHISE_SHARE. Consumer steps are documented but commented out because
they need a second account.

## Key Files

| File | Role |
| --- | --- |
| `README.md` | 10 diagram sections, guardrails, troubleshooting |
| `diagrams/franchise-sharing-board.html` | Offline teaching board, one panel per section |
| `ELI5.md` | Plain-language version |
| `sql/walkthrough.sql` | One Run All, re-runnable, single account |
| `sql/teardown.sql` | Drops the share, database, and warehouse |
| `tests/test_guide.py` | Documentation, SQL, and board invariants |

## Extension Playbook

1. Re-read data-sharing-intro, data-sharing-secure-views, data-sharing-gs,
   data-share-consumers, data-sharing-reader-create, and
   provider-listings-auto-fulfillment.
2. Change SQL in walkthrough.sql and run it twice on a dedicated test account
   (`snow sql -c <test_connection> -f ...`), then teardown.
3. Change a README section and its board panel together; keep ids stable.
4. Open the board from file:// and screenshot every changed panel; long
   labels overflow SVG boxes silently.
5. Run tests and `expire-projects.py --check`.

## Snowflake Objects

Warehouse SFE_SDS_FRANCHISE_WH; database SFE_FRANCHISE_HQ with schemas
PRIVATE and SHARED, three secure views, database roles OPS_READER and
FINANCE_READER; share SFE_FRANCHISE_SHARE.

## Gotchas

- SIMULATED_DATA_SHARING_CONSUMER only works when the running role owns the
  secure views (SYSADMIN here); verified, returns FG_SOUTH's 3 stores and 0
  rows for an unmapped name.
- Simulation accepts an account name that does not exist, so placeholder
  locators in the map are testable.
- Use a dedicated database for the share, not SNOWFLAKE_EXAMPLE, because
  GRANT USAGE ON DATABASE to a share names the whole database.
- Shares accept only secure objects by default.
- Views and base tables must share an owner or consumers get "Failure during
  expansion of shared view".
- Direct shares are same-region only; other regions need a private listing
  with auto-fulfillment (provider pays).
- Board: browser caches file:// aggressively; add a query string to reload.
