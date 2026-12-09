# Secure Data Sharing as a Franchise System: The Simple Version

> Simplified from: [README.md](README.md)

Pair-programmed by SE Community + Cortex Code | **Expires:** 2027-02-07

## One-Sentence Version

A restaurant brand can let every franchisee look at its data live, with each one seeing only their own stores, without ever sending anyone a copy.

## The Story

Picture a diner brand with headquarters (HQ) and dozens of franchise owners. Today, HQ probably emails spreadsheets or drops files on a server every night. Those files are out of date the minute they arrive, and HQ has no way to take them back.

Snowflake sharing works more like a window than a mailbox. HQ keeps one copy of the data. Each franchisee gets a window into it from their own Snowflake account. When HQ updates a number, everyone sees the new number on their next look.

The window is tinted. A franchisee who owns three stores in the South sees those three stores, and nothing else. HQ does this with a small lookup list: "this account belongs to the South group." Anyone not on the list sees nothing at all.

Data can flow the other way too. A franchisee can open their own window back to HQ for their register and labor data. HQ then sees the whole system in one place, still without collecting files.

## The Cast

- **Provider:** whoever owns the data and opens the window. Here, that is HQ.
- **Consumer:** whoever looks through the window. Here, each franchisee.
- **Share:** the window itself. It is a list of permissions, not a copy of data.
- **Secure view:** the tinted glass. It decides which rows a viewer sees and hides how it decides.
- **Entitlement table:** HQ's lookup list matching each Snowflake account to a franchise group.
- **Database role:** a shelf inside the share. One shelf has store sales, another has royalty bills.
- **Reader account:** a Snowflake account HQ sets up and pays for, for a franchisee who has none.
- **Private listing:** the way to reach a franchisee whose Snowflake account is in another region or cloud.

## What Changed

- Before: nightly files per franchisee. After: one live copy everyone reads.
- Before: files are copies that cannot be recalled. After: HQ removes an account and access stops.
- Before: one pipeline per franchisee. After: adding a franchisee is one list row and one command.
- Before: everyone sees the whole file or a hand-made cut. After: each sees only their stores, automatically.

## What to Watch Out For

- **Get the lookup list right.** A franchisee with the wrong account id on the list sees nothing, or the wrong stores.
- **Share views, not raw tables.** Raw tables would expose every franchisee's data and HQ's lookup list.
- **Reader accounts bill HQ with no limit.** Put a spending cap on each one.
- **Other regions cost HQ money.** Snowflake copies the data to that region, and HQ pays for it.
- **Franchisees cannot edit, copy, or rewind shared data.** If they need their own data, they build their own tables beside it.

## The One Thing to Remember

HQ keeps one copy, each franchisee sees only their slice, and turning off access is a single command.

> For the full technical details, see the source document.
