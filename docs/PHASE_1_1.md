# 1.1 · Local engineering baseline

17 December 2026 · Windows · Clean clone of `b5fe04f` with synthetic records.

## What runs locally

The static client calls Spring Boot 3.5.11. Access codes identify actors,
and the transactional `Bookings` service manages agreements. It checks
membership in PostgreSQL and serializes writes per booking. The Java core
keeps negotiation (`Agreement`), integer kuruş arithmetic (`SpendingPolicy`)
and actual service and drafts (`Dinner`) independent of HTTP. A simulated
delivery receipt cannot approve an order. Python extraction runs separately.

## Reproduce on Windows

| Check | Prerequisites used | Evidence |
| --- | --- | --- |
| `.\verify.ps1` | PowerShell, JDK 26.0.2 targeting Java 21 | 67 spending checks plus agreement, dinner and console demo passed |
| `.\backend.ps1` with browser enabled | Maven 3.9.11, Docker Engine 29.10.2, PostgreSQL 17, Chrome and Playwright | 5/5 passed, including the dispute flow and mobile width check |
| `.\backend.ps1 -Smoke` | Same backend tools | Packaged JAR accepted a buyer proposal and left it pending |
| `.\evaluate.ps1` | Python 3.12.13, Pillow 12.2.0, ReportLab 4.4.9, pypdfium2 4.30.0, Arial and Windows OCR | 7/7 passed including scanned PDF |

Run the Java check first. For the backend, start Docker Desktop with Linux
containers and provide Maven 3.9 on PATH or extract Maven 3.9.11 into
`.build/apache-maven-3.9.11`. The launcher uses a disposable
`postgres:17-alpine` database. The smoke check needs port 18081 free.
The interactive demo uses 8080 and discards records on exit.

For optional Chrome coverage, use Node (tested with 26.12.1) and installed
Chrome. Both Playwright and playwright-core must resolve from Node.
In a fresh PowerShell session at the repository root, an equivalent setup is

```powershell
npm install --prefix .build/browser --no-save playwright@1.60.0
$env:NODE_PATH = "$PWD\.build\browser\node_modules"
$env:CONCORD_BROWSER = '1'
.\backend.ps1
.\backend.ps1 -Smoke
```

## Consent regression

In [AgreementTest](../src/test/java/concord/AgreementTest.java), the buyer
accepts revision 1 at TRY 500,000 with excess review. The venue keeps the
limit and switches to full review. On TRY 543,000 served, that changes
the amount pending review from TRY 43,000 to TRY 543,000.

Revision 2 starts with zero approvals. The test rejects a late revision 1
acceptance, checks that venue acceptance alone leaves revision 2 inactive,
and verifies the new policy after fresh buyer acceptance. Revision 1 retains
its original consent. The previous limit-changing case still runs.

## Gaps and scope

- Maven was absent from PATH. The clean checkout lacked pypdfium2, causing
  both PDF tests to fail. This run reused local Maven, its dependency cache,
  and the PDF package under ignored `.build`. Cold downloads remain unverified.
- Docker Desktop was stopped. Docker access and Windows OCR required a host
  session outside the restricted shell. Playwright initially lacked access
  to playwright-core until NODE_PATH pointed to the complete package tree.
- JDK 26 produced Maven reflection and Mockito agent warnings. Pin the CI
  toolchain in 1.3 and rerun before upgrading Java.
- Temporary identities and disposable records limit this result to the demo.
  Revocation and concurrent counteroffers belong to 1.4. No model comparison,
  payment or external delivery was attempted.
