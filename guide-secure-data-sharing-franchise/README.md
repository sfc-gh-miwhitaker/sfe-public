![Guide](https://img.shields.io/badge/Type-Guide-blue)
![No Deploy](https://img.shields.io/badge/Deploy-None-lightgrey)
![Expires](https://img.shields.io/badge/Expires-2027--02--07-orange)
![Status](https://img.shields.io/badge/Status-Active-success)

# Secure Data Sharing, Explained as a Franchise System

A teaching guide to Snowflake Secure Data Sharing built on one picture: a restaurant franchisor (HQ) and the franchisee groups that run its stores. HQ keeps one copy of the data; each franchisee opens a live, read-only package that shows only their own stores. Every concept has a diagram, and a single SQL walkthrough builds the whole HQ side in one account.

**Audience:** Data teams, architects, and administrators at multi-unit businesses (franchise, dealer, distributor, or partner networks) who are new to Snowflake sharing.

Pair-programmed by SE Community + Cortex Code

**Created:** 2026-12-09 | **Last verified:** 2026-12-09 | **Expires:** 2027-02-07 | **Status:** ACTIVE

> **No support provided.** Reference only; validate before production use.

---

## Start Here

1. **Presenting?** Open [`diagrams/franchise-sharing-board.html`](diagrams/franchise-sharing-board.html) in a browser. It is a 10-panel teaching board (arrow keys to move) that works offline.
2. **Want proof?** Paste [`sql/walkthrough.sql`](sql/walkthrough.sql) into a Snowsight worksheet and select **Run All** (about one minute, no edits). It builds HQ's data, the secure views, the tiered roles, and the share, then shows what one franchisee would see. Remove it with [`sql/teardown.sql`](sql/teardown.sql).
3. **Prefer plain language?** Read [ELI5.md](ELI5.md).

The example brand, "Sunny Side Diner Co.", and all of its data are invented.

### The franchise, mapped to Snowflake

| In the franchise | In Snowflake |
| --- | --- |
| HQ and its systems of record | **Provider account** and its databases |
| The package HQ sends each franchisee | **Share**: a named set of grants, not a copy of data |
| What a franchisee is allowed to open | **Secure views** in the share |
| "You only see your own stores" | Secure view filtered by **`CURRENT_ACCOUNT()`** against an entitlement table |
| Operators see sales; the back office sees royalties | **Database roles** inside the share |
| The franchisee's own back office | **Consumer account**: `CREATE DATABASE ... FROM SHARE` |
| A small franchisee with no Snowflake account | **Reader account**, created and paid for by HQ |
| Franchisees sending results back to HQ | **Reverse share**: the franchisee becomes a provider |
| Franchisees in another region or cloud | **Private listing** with Cross-Cloud Auto-Fulfillment |
| Ending the franchise agreement | **`ALTER SHARE ... REMOVE ACCOUNTS`**: access stops immediately |

---

## 1. The franchise system at a glance

```mermaid
flowchart LR
    subgraph hq [Franchisor HQ - provider account]
        data[(One copy of brand data)]
        share{{SFE_FRANCHISE_SHARE}}
        data --> share
    end
    share -->|live, read-only| north[Franchisee North - own account]
    share -->|live, read-only| south[Franchisee South - own account]
    share -->|live, read-only| west[Franchisee West - own account]
    share -->|live, read-only| small[Small franchisee - reader account run by HQ]
```

HQ owns the data and pays to store it once. Each franchisee queries it from their own account with their own warehouse. Nobody receives a file.

## 2. Why not just send files?

```mermaid
flowchart TB
    subgraph old [The old way - extracts]
        o1[(HQ data)] --> o2[Nightly export per franchisee]
        o2 --> o3[SFTP or email]
        o3 --> o4[(Franchisee copy, already stale)]
    end
    subgraph new [Secure Data Sharing]
        n1[(HQ data)] --> n2{{Share}}
        n2 --> n3[Franchisee queries current data]
    end
```

With sharing, no data is copied or transferred between accounts, shared data takes no storage in the consumer account, and updates on HQ's side are visible to franchisees right away. There is no pipeline per franchisee to build, schedule, or debug.

## 3. Anatomy of the package

```mermaid
flowchart LR
    subgraph db [Database SFE_FRANCHISE_HQ]
        subgraph priv [Schema PRIVATE - never shared]
            t1[(STORES)]
            t2[(DAILY_SALES)]
            t3[(ROYALTY_STATEMENTS)]
            t4[(FRANCHISEE_ENTITLEMENTS)]
        end
        subgraph pub [Schema SHARED]
            v1[STORES_V secure view]
            v2[DAILY_SALES_V secure view]
            v3[ROYALTY_STATEMENTS_V secure view]
        end
        ops([Database role OPS_READER])
        fin([Database role FINANCE_READER])
        t1 --> v1
        t2 --> v2
        t3 --> v3
        t4 -.filters.-> v1
        t4 -.filters.-> v2
        t4 -.filters.-> v3
        v1 --> ops
        v2 --> ops
        v3 --> fin
    end
    ops --> share{{Share}}
    fin --> share
```

The rule the diagram encodes: **base tables stay in a private schema, and only secure views go in the share.** A secure view hides its definition from the consumer and blocks optimizer shortcuts that could reveal filtered-out rows. Shares accept only secure objects by default.

## 4. "You only see your own stores"

```mermaid
sequenceDiagram
    participant F as Franchisee South user
    participant V as STORES_V secure view
    participant E as FRANCHISEE_ENTITLEMENTS
    participant T as STORES base table
    F->>V: SELECT * FROM STORES_V
    V->>V: CURRENT_ACCOUNT() returns the South account
    V->>E: Which franchisee is this account?
    E-->>V: FG_SOUTH
    V->>T: Rows where franchisee_id = FG_SOUTH
    T-->>F: 3 stores, never North or West
```

One share serves every franchisee. The view joins to an entitlement table on `CURRENT_ACCOUNT()`, which returns the account running the query, so each franchisee gets a different slice of the same view. HQ's own account maps to `*` and sees everything. An account that is not in the table sees zero rows.

```sql
CREATE OR REPLACE SECURE VIEW SFE_FRANCHISE_HQ.SHARED.STORES_V AS
SELECT s.store_id, s.franchisee_id, s.store_name, s.city, s.state, s.opened_on
FROM SFE_FRANCHISE_HQ.PRIVATE.STORES s
JOIN SFE_FRANCHISE_HQ.PRIVATE.FRANCHISEE_ENTITLEMENTS e
  ON e.consumer_account = CURRENT_ACCOUNT()
 AND (e.franchisee_id = s.franchisee_id OR e.franchisee_id = '*');
```

**Test before you share.** HQ can see exactly what a franchisee would see without a second account:

```sql
ALTER SESSION SET SIMULATED_DATA_SHARING_CONSUMER = 'FGSOUTH01';
SELECT franchisee_id, COUNT(*) FROM SFE_FRANCHISE_HQ.SHARED.STORES_V GROUP BY 1;
ALTER SESSION UNSET SIMULATED_DATA_SHARING_CONSUMER;
```

The role running the simulation must own the views. In the walkthrough this returns only FG_SOUTH's 3 stores, and an unmapped account returns 0 rows.

Adding franchisee number 200 is one row in the entitlement table and one `ALTER SHARE ... ADD ACCOUNTS`. No new views, no new share.

## 5. Different people, different shelves

```mermaid
flowchart LR
    subgraph share [Share from HQ]
        ops([OPS_READER])
        fin([FINANCE_READER])
    end
    subgraph fz [Franchisee account]
        gm[Role RESTAURANT_OPS - GMs and district managers]
        bo[Role BACK_OFFICE - controller and owner]
    end
    ops -->|stores, daily sales| gm
    fin -->|royalty and ad fund statements| bo
```

Database roles split one share into tiers. The franchisee's administrator decides which of their own roles receive each one:

```sql
-- In the franchisee's account
CREATE DATABASE FRANCHISE_HQ FROM SHARE <org_name>.<hq_account_name>.SFE_FRANCHISE_SHARE;
GRANT DATABASE ROLE FRANCHISE_HQ.OPS_READER     TO ROLE RESTAURANT_OPS;
GRANT DATABASE ROLE FRANCHISE_HQ.FINANCE_READER TO ROLE BACK_OFFICE;
```

HQ controls *what* each tier contains. The franchisee controls *who* in their company gets each tier.

## 6. Data flows both ways

```mermaid
flowchart LR
    subgraph hq [HQ account]
        brand[(Menu, pricing, royalty statements)]
        sysview[System-wide sales view]
    end
    subgraph fz [Franchisee account]
        pos[(POS and labor data)]
    end
    brand -->|share from HQ| fz
    pos -->|reverse share from franchisee| sysview
```

A share is one-way, but any account can be a provider. A franchisee can share its POS or labor data back to HQ with its own share. HQ then joins every franchisee's inbound share into one system-wide view, without collecting files. Each side controls what it sends and can revoke its own share.

## 7. Franchisees in another region or cloud

```mermaid
flowchart LR
    subgraph east [HQ region - AWS us-east]
        hq[(HQ data)] --> listing[Private listing]
    end
    listing -->|Cross-Cloud Auto-Fulfillment| ssa[(Snowflake-managed copy in the remote region)]
    subgraph west [Franchisee region - Azure west]
        ssa --> fz[Franchisee account]
    end
```

A direct share works only between accounts in the same region. For a franchisee in another region or cloud, HQ attaches the share to a **private listing** that names that franchisee's account. Snowsight detects the remote region and turns on Cross-Cloud Auto-Fulfillment, which replicates the data to the remote region after the franchisee gets the listing and refreshes it on a schedule HQ sets (between 1 minute and 8 days). HQ pays for that replication and the remote storage. The secure views and entitlement map still apply.

## 8. Who pays for what

```mermaid
flowchart TB
    storage[Storage of shared data] --> hqpay[HQ pays]
    compute[Queries by a franchisee with its own account] --> fzpay[Franchisee pays with its own warehouse]
    reader[Queries in a reader account] --> hqpay
    repl[Cross-region replication and remote storage] --> hqpay
```

| Cost | Paid by |
| --- | --- |
| Storing the shared data | HQ (stored once, no consumer storage) |
| Franchisee queries from their own account | The franchisee |
| Queries in a reader account | HQ, because HQ owns the reader account |
| Auto-fulfillment to other regions | HQ |
| Building and maintaining the share | Nothing extra; a share is metadata |

## 9. Which pattern should we use?

```mermaid
flowchart TD
    q1{Does the franchisee have a Snowflake account?}
    q1 -->|No| reader[Create a reader account - HQ pays compute]
    q1 -->|Yes| q2{Same region as HQ?}
    q2 -->|No| listing[Private listing with auto-fulfillment]
    q2 -->|Yes| q3{Same data shape for every franchisee?}
    q3 -->|Yes| one[One share plus entitlement table - recommended]
    q3 -->|No, very different packages| many[A share per franchisee tier]
```

For a franchise system, **one share filtered by an entitlement table** scales to hundreds of franchisees with one set of views to maintain. Separate shares are reasonable only when franchisee groups get truly different packages.

## 10. The franchise lifecycle

```mermaid
flowchart LR
    a[Sign agreement] --> b[Add a row to FRANCHISEE_ENTITLEMENTS]
    b --> c[ALTER SHARE ADD ACCOUNTS]
    c --> d[Franchisee creates database from share]
    d --> e[Monitor usage]
    e --> f[ALTER SHARE REMOVE ACCOUNTS]
    f --> g[Access ends on the next query]
```

Revoking is instant because nothing was ever copied. There is no file to claw back.

---

## Guardrails worth teaching

- **Read-only for consumers.** A franchisee cannot insert, update, or create objects in the shared database, and cannot clone it or use Time Travel on it. To add their own data, they build their own tables and join to the shared views.
- **Secure views, not tables.** Share secure views over a private schema so base tables, mapping tables, and view logic never leave HQ.
- **Policies still apply.** Masking and row access policies on shared objects are enforced for the consumer. To grant policy-based access to a tier, write the policy with `IS_DATABASE_ROLE_IN_SESSION` and a shared database role; HQ's own account roles do not exist in the franchisee's account.
- **Resharing only when allowed.** A franchisee can reshare an imported database only when resharing is allowed for it.
- **Reader accounts are limited and HQ pays.** Reader accounts can query and create things like materialized views, but cannot load or modify data. Their warehouses bill to HQ with no cap, so set a resource monitor on each. A provider can create 75 reader accounts by default, in HQ's own region and edition.

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| Franchisee sees zero rows | Their account locator is not in `FRANCHISEE_ENTITLEMENTS`, or the value differs from `CURRENT_ACCOUNT()` in their account. Have them run `SELECT CURRENT_ACCOUNT();` and store that value. |
| `Shared view consumer simulation requires that executing role owns the view` | Run the simulation as the role that owns the views (SYSADMIN in the walkthrough). |
| Error granting a regular view to the share | Shares accept only secure objects by default. Recreate it as `SECURE VIEW`. |
| Franchisee cannot see the share at all | The account is in another region. Use a private listing (section 7). |
| `Failure during expansion of shared view` for the consumer | The view and its base tables have different owners. Keep them owned by the same role. |
| Cannot create the share | Use ACCOUNTADMIN or a role granted `CREATE SHARE`. |

## Related Guides

- [About Secure Data Sharing](https://docs.snowflake.com/en/user-guide/data-sharing-intro)
- [Use secure objects to control data access](https://docs.snowflake.com/en/user-guide/data-sharing-secure-views)
- [Share secure database objects with database roles](https://docs.snowflake.com/en/user-guide/data-sharing-gs)
- [Reader accounts](https://docs.snowflake.com/en/user-guide/data-sharing-reader-create)
- [Auto-fulfillment for listings](https://docs.snowflake.com/en/collaboration/provider-listings-auto-fulfillment)

## External References

- [Create and configure shares](https://docs.snowflake.com/en/user-guide/data-sharing-provider)
- [Share data from multiple databases](https://docs.snowflake.com/en/user-guide/data-sharing-multiple-db)
- [CREATE SHARE](https://docs.snowflake.com/en/sql-reference/sql/create-share)
- [Reshare incoming data as a resharer](https://docs.snowflake.com/en/collaboration/resharing-as-resharer)
