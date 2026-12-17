# Two engineering harnesses

## Development

Today verify.ps1 compiles the Java examples and exercises policy, negotiation and service decisions. backend.ps1 adds disposable PostgreSQL and HTTP checks. evaluate.ps1 runs a separate document suite. Keep test data synthetic and review the diff. Future CI should repeat these checks in a clean environment. Keep generated artifacts, local models and credentials out of version control.

A coding assistant receives only the task, approved examples, relevant types and current test failures. It may suggest patches and run local tests. Require explicit human decisions for production access, external communication, publishing, new spending or changes to billing semantics. Capture recurring mistakes as regression tests. Never grant a coding agent production database access.

## Runtime • Sentinel

The local comparison has a scope and operation check, a per-case elapsed time, call and context budget, in-memory event summaries and aggregate scores. The trace replay, prompt registry and reviewer-effort controls below remain targets.

Start with an in-process evaluator. Leave a standalone product decision open until a second consumer exists. Represent a trace as an ordered series of authorized operations. Keep only an opaque scenario ID, job scope, step name, tool, decision, evidence reference, model and prompt versions, token counts, elapsed time and outcome. No raw customer text or hidden model reasoning.

1. Check job scope and the tool allowlist before each step.
2. Enforce a maximum time, call count and token budget. No paid fallback. Fail closed on missing scope and stop for review on missing evidence.
3. Automate low-risk extraction, validation, comparison and draft preparation. Require humans to approve changes, accept terms, submit invoices, decide disputes and communicate externally.
4. Score both output and actions. A correct amount obtained from an unrelated organization fails the entire case.
5. Compare single-pass and multi-step runs on identical fixtures. Promote orchestration only if fewer critical mistakes or lower review time justify its extra cost.

A synthetic trace should let a reviewer identify the source page, validation result and stopping reason. Observability must not turn into a second copy of a contract.
