# Delivery roadmap

Advance on working evidence rather than deadlines. Each stage ends with a demonstration and an explanation of a failure case. Discovery with synthetic scenarios can run alongside engineering.

The [demo](DEMO.md) covers stage 1 and selected acceptance cases from stages 2–6. These demonstrations do not complete a production security review or a held-out model evaluation. Stage 7 remains open. Use the [field rehearsal](DISCOVERY.md) before considering real records.

## Hybrid delivery targets

Plan seven [two-hour sessions](LEARNING_PATH.md) per week, including the weekly review. That gives 8 h 24 min for delivery and 5 h 36 min for learning. Reforecast every four weeks using demonstrated progress and unresolved failures. Preserve the learning allocation when work slips and defer optional features first.

| Window | Product priority | Demonstration before advancing |
| --- | --- | --- |
| Weeks 1–4 | Strengthen agreement history, access revocation and transaction tests. Prepare the first synthetic discovery exercise. | Replay a stale approval, revoke a cashier assignment and prove that a reused connection exposes no other booking. |
| Weeks 5–8 | Introduce durable development storage, migrations, restore tests and membership lifecycle in isolation. Keep the disposable demo. | Restart and restore a synthetic dinner with the same revision, decisions and totals. Repeat isolation checks. |
| Weeks 9–12 | Improve dispute handling, notification retries and the three role views. Rehearse with fictional bills. | Each role can explain the next action after silence, an exception and a corrected draft. No duplicate orders or notifications. |
| Months 4–6 | Prepare a prospective pilot demonstration, rehearse recovery and complete a readiness review. Evaluate optional extraction only if it addresses observed review effort. | Two independent buyer–venue pairs can be shown the full synthetic flow with inference disabled. Record open risks and owner decisions. |
| Months 7–12 and beyond | Prioritize verified user problems, support, reliability under load and independent assessments. | Review adoption, incident response and service targets before expanding. |

The four-to-six-month target is a synthetic demonstration. A live pilot depends on stage 7, including explicit permission. Obtain authorization before outreach. The core workflow must remain usable without a model.

## Capability checklist

| Stage | Scope | Exit evidence |
| --- | --- | --- |
| 0 • Policy example | Java value types, exact amounts, overrun options | Runnable checks and a no-response walkthrough. Available now |
| 1 • Negotiation | Offers, counteroffers, revisions, two independent acceptances | Prove stale acceptance cannot activate a changed offer. Demonstrate through Spring Boot HTTP requests |
| 2 • Isolation | PostgreSQL transactions, membership, access policies and restricted audit | Two buyers at one venue and one buyer at two venues. Exercise permitted and denied views before expanding to 100 synthetic venues |
| 3 • Service and billing | Record fulfillment, hold orders, review alerts and retries, issue draft and route dispute | Close a 200-person session with a missing response and a duplicate submission. Show the off-platform payment boundary |
| 4 • ClauseFlow | Local PDF text and OCR, evidence-backed fields, conflicts and abstention | Compare rules and three local models on frozen examples. No paid services |
| 5 • Sentinel | Trace validation, regression checks, context and cost controls | Replay decisions, stop unsafe operations, report accuracy and reviewer effort. Decide later on standalone packaging |
| 6 • Product demonstration | Brand study, web client, landing page, demo and operating documentation | Both parties can demonstrate their own flow without seeing each other's private data |
| 7 • Commercial readiness | Field research, legal and accounting review, security assessment, support and incident procedures | Recorded expert decisions, controls and explicit permission before any real data or live pilot |

Keep split billing, independent agents, additional industries and infrastructure integrations in the backlog. Move them forward only when an observed need changes the next decision. No bank connection, funds custody or direct payment is planned.
