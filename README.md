# Concord

Concord helps a supplier and a corporate buyer agree on deferred billing terms before service, record actual consumption and resolve exceptions together. The first scenario is a company dinner for 200 employees. The buyer pays the venue outside Concord.

**Stage — local synthetic prototype.** Java handles revision-specific consent, service, review and draft corrections. The Spring Boot demo uses PostgreSQL, temporary role codes, a simulated notification worker and a web client. A separate offline experiment evaluates document suggestions. No real customer data, messaging, fiscal documents or payments.

## Durable development database

Use [the storage-only profile](docs/PHASE_2_2.md) with `./durable.ps1`.
Run `./durable.ps1 -Test` for migration, restart, tenant isolation and
[backup recovery checks](docs/PHASE_2_5.md) on disposable data.
The demo still runs independently through `./backend.ps1`.

## Set up all local checks on Windows x64

Use PowerShell 7, Git, curl, tar, Python 3.12 with pip, Node with npm,
Chrome, Windows OCR with Arial and a running Docker Desktop in Linux mode.
From the repository root run the following in a fresh shell.

```powershell
.\setup.ps1
.\evaluate.ps1
$env:CONCORD_BROWSER = '1'
.\backend.ps1
.\backend.ps1 -Smoke
```

Setup downloads checksum-verified Temurin 21 and Maven 3.9.11 plus
Playwright and PDF dependencies into ignored `.build`. It leaves system
Java settings unchanged. Setup and evaluation prefer the bundled Codex
Python when present. Pass the same `-Python` executable to both scripts
to override it. The backend downloads Maven dependencies and the Docker
image on first use. See [review and release checks](docs/RELEASE.md).

## Try the first decision

Use a JDK that supports Java 21 as a compilation target. From the repository root on Windows, point JAVA_HOME to your JDK if necessary and run:

```powershell
.\verify.ps1
```

Or run these commands with the JDK on PATH:

```sh
javac --release 21 -encoding UTF-8 -d .build src/main/java/concord/*.java src/test/java/concord/*.java
java -cp .build concord.SpendingPolicyTest
java -cp .build concord.AgreementTest
java -cp .build concord.DinnerTest
java -cp .build concord.Demo
```

No dependency downloads, accounts, credentials or network calls are required. The test program throws on failure even when JVM assertions are disabled.

A venue has served TRY 490,000 against a TRY 500,000 limit. A new order costs TRY 53,000. Nobody answers the approval request before closing.

| Agreed handling | Actually served (TRY) | Within commitment | Awaiting review |
| --- | ---: | ---: | ---: |
| Review excess | 543,000 | 500,000 | 43,000 |
| Review total | 543,000 | 0 | 543,000 |
| Require prior approval | 490,000 | 490,000 | 0 |

The last row holds the entire new order. An unserved order is excluded. If it was already served, record all 543,000 and flag the exception. “Within commitment” is a workflow classification. It does not establish legal liability, collectability or payment.

## Run the full local demo on Windows

Use a JDK supporting Java 21, Docker Desktop with Linux containers, and Maven 3.9 on PATH or Maven 3.9.11 under `.build`. The scripts resolve the JDK without changing machine settings. The first run needs the official PostgreSQL 17 Alpine image and Maven Central dependencies. The public port is bound to loopback.

```powershell
.\backend.ps1          # Domain and database-backed HTTP tests
.\backend.ps1 -Smoke   # Package, launch, submit one proposal, stop
.\backend.ps1 -Run     # Keep the synthetic session running
```

Open [the demo](http://127.0.0.1:8080) in three tabs. The launcher displays one temporary code per role. Use the whole line starting with the role name. Never redirect the interactive output or share codes. Each run uses a new disposable database. Ctrl+C stops the demo and discards its records.

1. Use the buyer code and an empty agreement ID. Propose TRY 500,000 with prior approval. Accept revision 1. Copy the agreement ID.
2. Use the venue code and that ID in another tab. Counter at TRY 550,000 and accept revision 2. Refresh the buyer tab. Verify that the buyer must accept again, then confirm 200 guests.
3. Use the cashier code and the same ID. Start service and record TRY 490,000. Add TRY 70,000. The second order stays on hold. Wait for a local delivery retry and refresh. The receipt grants no consent.
4. Close without answering. The draft shows TRY 490,000. Refresh the buyer tab to review or dispute. After a dispute the cashier can submit a linked correction and another draft. No money moves.

For an automated Chrome walkthrough install Playwright 1.60 with Node and Chrome available, set `$env:CONCORD_BROWSER='1'` and run `.\backend.ps1`. Test screenshots are kept under `.build`. The [API and boundaries](docs/DEMO.md) include a repeatable interview exercise. [Document evaluation](docs/EVALUATION.md) runs separately.

## Where to start

- [Product vision](docs/PRODUCT_VISION.md) and [requirements with acceptance examples](docs/PRD.md)
- [Architecture](docs/ARCHITECTURE.md), [decision records](docs/decisions/README.md) and [access boundaries](docs/SECURITY_MODEL.md)
- [ClauseFlow](docs/AI_ARCHITECTURE.md), [Sentinel and developer tooling](docs/HARNESS_ENGINEERING.md) and [evaluation design](docs/EVALUATION.md)
- [SaaS roadmap with 10 phases and 41 subphases](docs/ROADMAP.md), [learning path](docs/LEARNING_PATH.md) and [mentorship](MENTORSHIP.md)

Read [SpendingPolicy](src/main/java/concord/SpendingPolicy.java) next to [its examples](src/test/java/concord/SpendingPolicyTest.java), then trace the [revision example](src/test/java/concord/AgreementTest.java). Keep policy decisions independent of HTTP and document inference.
