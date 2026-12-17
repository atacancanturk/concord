# Hybrid learning and delivery

Use seven two-hour sessions per week. The seventh includes the interview. Teach in Turkish and write repository artifacts in English. Use the [demo](DEMO.md) as the starting point and the [roadmap](ROADMAP.md) to pick one small outcome each day.

| Minutes | Activity | Allocation |
| --- | --- | --- |
| 10 | Predict an outcome and explain the business risk | Learning |
| 15 | Trace one worked example in the current code | Learning |
| 50 | Implement one change or reproduce a gap with a test | Delivery |
| 22 | Run affected checks and update the example | Delivery |
| 23 | Practice a variation, explain the result and get feedback | Learning |

Daily totals are 72 minutes for product delivery and 48 minutes for learning. Keep the same split on review day. Use the delivery block for verification and the learning block for the interview and feedback.

## First seven sessions

| Day | Product task | Learning evidence |
| --- | --- | --- |
| 1 | Run .\verify.ps1 and trace the TRY 500,000 to 550,000 counteroffer in AgreementTest. Record which side accepted each revision. | Explain why revision 1 keeps the original consent while revision 2 starts empty. |
| 2 | Add a case changing only the overrun mode at the same ceiling. | Explain immutable records and why matching amounts cannot establish consent. |
| 3 | Test repeated supplier acceptance and reversed acceptance order. | Explain how a set prevents duplicate consent. |
| 4 | Exercise the same-limit counteroffer over HTTP. | Distinguish a successful retry from a stale request returning 409. |
| 5 | Check that a cashier cannot negotiate or see either revision history. | Trace the role check and the response fields. |
| 6 | Test simultaneous acceptance and counteroffer. | Explain which result is valid for each lock order. |
| 7 | Run .\backend.ps1 and demonstrate one fixed failure with synthetic data. | Explain one trade-off, one edge case and one failure. Choose the next exercise. |

## First worked example

Current consumption is TRY 490,000. A TRY 53,000 order would put the venue TRY 43,000 over the ceiling. If prior approval is required, hold the whole order. The projected amount answers whether to serve. Only actual service belongs in the closing calculation. If a cashier reports that the order already arrived at the table, preserve the full amount and route the exception.

## Weekly interview

Why does the policy need a revision number? Which fields make an acceptance valid? What happens if two requests race? Why is money stored in integer minor units? What can an audit reader see that the cashier cannot? Answer with one example and one test for each concept already covered.

Teach HTTP alongside routes, isolation alongside the shared records, transactions alongside competing orders and evaluation alongside real extraction failures. Later introduce architectural patterns one concrete trade-off at a time.

## Follow-up practice

| Window | Exercise | Interview prompt |
| --- | --- | --- |
| Weeks 2–4 | Access revocation, pooled connections and concurrent orders | How can a reused connection expose another booking? |
| Weeks 5–8 | Migrate and restore a synthetic database | How can we prove that both acceptances survived? |
| Weeks 9–12 | Dispute, correction and delivery retry across three roles | Why does a receipt grant no consent? |
| Weeks 13–22 | Account recovery and role-based synthetic demo | What should a removed member still see? |
| Weeks 23–34 | Deployment, restore drills and subscriptions | What happens to open disputes after cancellation? |
| Weeks 35–40 | Review pilot readiness | What would block live data access? |
| Weeks 41–52 | Assess pilot evidence and release readiness | Which evidence justifies expanding the pilot? |

Every four weeks, compare completed demonstrations with the roadmap. Adapt the scope to the observed pace.
