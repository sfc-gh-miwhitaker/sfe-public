# Govern a CoCo Desktop Rollout, in Plain Language

> Simplified from: [README.md](README.md)

Pair-programmed by SE Community + Cortex Code

**Created:** 2026-11-30 | **Last verified:** 2026-11-30 | **Expires:** 2027-01-29 | **Status:** ACTIVE

## One-Sentence Version

You can roll CoCo out safely by choosing who gets it, capping what it can do in Snowflake, locking laptop folders on Macs, and checking its activity log.

## The Story

Think of CoCo as a contractor you are letting into employees' houses. CoCo is Snowflake's AI coding assistant, and each house is a laptop. The original worry was narrow: "Can I keep the contractor out of the study, the Downloads folder?" The real worry is broader: "Can I let contractors in without losing control?"

So you plan the whole visit. You decide which houses get a contractor at all. You give the contractor a keyring that opens fewer doors than the homeowner's own keys. You put the study behind a lock the house itself enforces. And you keep a visitor log of every room the contractor entered.

Some of those locks are real and some are polite notes. A note on the study door usually works, because in testing CoCo refused even when the user asked it directly. But a note is not a lock, and the homeowner can take it down.

One lock failed in testing. The smaller keyring, called a Restricted Session Scope, did not apply when CoCo ran in a terminal. CoCo could still write tables and switch to the most powerful admin role. So the guide tells you to check that lock on every version of CoCo before trusting it.

You can also hand every contractor the same binder of approved procedures. That is a profile with skills. It makes the right way the easy way, and the visitor log shows which procedures were used. But a contractor can still bring their own binder or skip a page, so the binder is help, not a lock.

## The Cast

- **CoCo Desktop:** the CoCo app. The Mac treats everything it launches as CoCo, so one Mac rule covers all of it.
- **CoCo CLI:** CoCo typed into a terminal. The Mac sees the terminal, not CoCo, so the app rule misses it.
- **MDM:** the system IT uses to push settings to laptops, such as Jamf or Intune.
- **PPPC profile:** an Apple privacy rule pushed by MDM that can permanently deny one app a folder.
- **CoCo policy:** a settings file that turns CoCo tools on or off, turns off saved chat history, and blocks "approve everything" mode.
- **Restricted Session Scope (RSS):** a cap on what an agent may do in Snowflake, below the user's own access.
- **Agent-aware masking:** a column rule that hides values from agents but not from people. It worked in testing.
- **Profile:** a named setup an admin creates, with a model, standing instructions, and a set of skills.
- **Skill:** a written procedure CoCo follows for one kind of task. Approved skills live in Snowflake's Skills Catalog, where each version is scanned for security problems.
- **Activity log:** a Snowflake table that records each prompt and each file or shell action CoCo took on a laptop.

## What Changed

- Before: the goal was one switch that blocks Downloads.
- After: the goal is a rollout plan with eight decisions, from access to proof.
- Before: Windows looked like a dead end, since nothing blocks the read.
- After: the activity log shows which files CoCo was asked to open, on Windows too.
- Before: the admin cap on agents looked like a finished control.
- After: you confirm it is active on each CoCo version, and rely on masking where it is not.

## What to Watch Out For

- **The terminal version slips past laptop rules.** Give CoCo only to people you trust with it, and turn the terminal version off for others.
- **The terminal version can switch its own policy off.** One built-in command disables the CoCo policy for that user. Snowflake-side controls still hold.
- **Windows cannot block one app from one folder.** You can block changes, block sensitive files by content, and log reads.
- **The log can miss entries.** Snowflake says delivery is best effort, so a gap is not proof of nothing.
- **Admin rights undo laptop locks.** A local administrator, or an unsupervised Mac, can remove the rules.
- **Users can still hand over a file.** Attaching or dragging a file into the chat is the user choosing to share it.
- **Skill suggestions can't be switched off.** CoCo can suggest catalog skills on its own. Limit what it can suggest by who can see each skill.
- **Personal laptops are out of reach.** Use your sign-in provider's device checks.

## The One Thing to Remember

Snowflake decides who uses CoCo and what it can touch in Snowflake. The laptop decides what files it can open. The activity log shows what it did.

> For the full technical details, see the source document.
