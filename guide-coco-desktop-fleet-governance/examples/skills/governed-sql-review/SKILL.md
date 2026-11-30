---
name: governed-sql-review
description: "Review a Snowflake SQL statement against team conventions before it runs: explicit column lists, a date filter on large tables, no ACCOUNTADMIN, and read-only unless the user asks for a change. Use when the user asks to review, check, or approve SQL."
---

# Governed SQL review

Pair-programmed by SE Community + Cortex Code

Sample skill for guide-coco-desktop-fleet-governance. It shows how a platform team ships a
team convention through a profile instead of asking each user to install it.

## Steps

1. Start your reply with the line `governed-sql-review loaded`, so testers can see that this
   skill was used.
2. Read the SQL the user supplied. Do not run it.
3. Check it against these conventions and list each one as pass or fail:
   - Selects named columns, not `SELECT *`.
   - Filters large tables by date or another partition column.
   - Does not use `USE ROLE ACCOUNTADMIN` or other administrator roles.
   - Is read-only, unless the user asked for a change.
4. For each failure, show the corrected SQL.
5. Ask before running anything.
