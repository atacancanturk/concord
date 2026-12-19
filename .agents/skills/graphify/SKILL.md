---
name: graphify
description: Use Graphify for Concord when requested or for cross-file Java dependency and impact questions. Prefer direct lookup for single-file edits.
---

# Concord code graph

Run from the Concord repository root in PowerShell. Use the project-local Graphify CLI. Set the environment in each shell invocation.

```powershell
$env:GRAPHIFY_OUT = "$PWD/.build/graphify-out"
$env:PYTHONUTF8 = '1'
$graphify = "$PWD/.build/graphify-env/Scripts/graphify.exe"
& $graphify query 'Bookings' --budget 350
```

Replace Bookings with a relevant symbol. For a single file use `& $graphify outline src/main/java/concord/web/Bookings.java`. If the index is missing or source changes make it stale, rebuild with `& $graphify update src` when workspace writes are allowed. The local HTML map is under .build/graphify-out/graph.html.

The graph covers supported files in src only. Check db/*.sql, documentation, application.properties and Spring wiring directly when relevant. Check source and tests before relying on inferred or truncated edges. Avoid sending project data to external services. Do not install hooks, modify AGENTS.md or commit generated indexes.
