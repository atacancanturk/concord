# Concord

Follow MENTORSHIP.md and use docs/ROADMAP.md for subphase IDs.

## Graphify from subphase 2.1 onward

Apply this automatically in the main conversation and every Concord task
covering Phase 2 or later. Do not wait for a slash command.

1. At each subphase start and before exploring code in a resumed session,
   run `./scripts/graphify.ps1 -Query 'Bookings'` from the root in PowerShell 7.
   Replace Bookings with a relevant existing symbol. Use the results to
   choose files and tests. For cross-file changes, check affected callers
   and tests before editing. See .agents/skills/graphify/SKILL.md for details.
2. Verify findings in source and tests. Inspect SQL, configuration, Spring
   wiring and docs directly. The local graph only covers supported src files.
3. After final edits and checks for **each** subphase, including docs-only
   work, run `./scripts/graphify.ps1` before reporting completion or starting
   the next ID. Record the ID and result (updated, unchanged or failed)
   alongside acceptance evidence. Repeat after any further source edits.

If Graphify fails, diagnose locally, retry and disclose any unresolved
failure. Continue with direct inspection and leave the refresh pending.
Keep the graph local under .build. Never commit indexes or send source to
external graph services.

For a fresh Windows checkout with Python 3.12, run
`py -3.12 -m venv .build/graphify-env` then
`./.build/graphify-env/Scripts/python.exe -m pip install graphifyy==0.9.131`.
