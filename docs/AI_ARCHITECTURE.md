# ClauseFlow • Document interpretation

The [offline experiment](EVALUATION.md) implements a small Turkish label parser, per-page text extraction, Windows OCR for image-only pages, evidence spans and a limit comparison. Coordinates, mixed-page OCR, document authorization, cross-revision reasoning and the reviewer workflow below remain design targets. All three tested models produced unsupported amounts.

The signed-off proposal revision controls the workflow. Documents supplement it. Extracted terms remain suggestions until an authorized human reviews them and both sides accept any change.

## Processing path

1. Validate an authorized synthetic PDF, record its version and hash, and extract text by page. Use local OCR on scanned pages. Preserve page numbers and coordinates. Flag unreadable digits.
2. Identify candidate amounts, ceilings, due dates, penalty clauses and exceptions. Start with text rules to establish a baseline. Use the model only for the next comparison.
3. Return typed candidates with field, original text span, normalized value, currency, scope, page, revision and uncertainty reason. Distinguish a missing term from an unreadable term. Never fill a missing limit with zero.
4. Compare contradictory clauses, appendices and version dates. Link both passages. If precedence is ambiguous, abstain and ask the reviewer. Do not apply a penalty or infer legal meaning.
5. Validate types, currencies and arithmetic in code. A designated reviewer sees each suggestion and supporting evidence. Persist their decision separately. An extracted rule cannot change an active agreement.

Example draft for an unclear scan:

```json
{"field":"spending_limit","value_minor":null,"currency":"TRY","decision":"abstain","reason":"unreadable_digit","evidence":[{"revision":2,"page":4,"text":"500.?00 TL"}]}
```

## Execution choices

| Path | Operating cost | Benefit | Risk and decision |
| --- | --- | --- | --- |
| Local | No per-token vendor fee, still uses power and time | Direct control over files and repeatability | Memory pressure, OCR quality and model licensing. First experiment |
| Hosted | Metered input, output, OCR and retries depending on provider | Less local setup and access to larger models | External recipient and billing. Deferred |
| Hybrid | Local cost plus hosted usage and routing work | Can route selected, approved tasks | Misrouting and inconsistent output. Reconsider after measured need |

For a 12 GB GPU, begin with a small quantized candidate, one process and a short page window. Compare a second model on the identical documents, one at a time. Record actual peak VRAM, CPU fallback, latency and context truncation. Do not assume a model fits from parameter count alone. Verify licensing and remote features before installing. No model is downloaded or selected by this plan.

Send no customer records to inference or logging. Treat document text as evidence, never as executable instructions. The first workflow is bounded and sequential. Add retrieval only when the evidence set exceeds the useful window. Add multiple agents only after measuring whether independent extraction and verification improve results.

See [Ollama local controls](https://docs.ollama.com/faq) and [context and memory](https://docs.ollama.com/context-length).
