# 1.3 · Review and release checklist

## Branch review

Start a short-lived branch such as `fix/1.4-revocation` from updated
`main`. Keep one roadmap objective per pull request. Include the failing
example, expected behavior, verification evidence and rollback plan in
the [template](../.github/pull_request_template.md).

Before merging, ask a reviewer other than the author to reproduce the
failure and review the latest diff. Resolve comments and rerun checks after
changes. For GitHub enforcement, configure a main branch rule requiring
a pull request, one independent approval, dismissal of stale approvals,
resolved conversations and the successful `verify` job after its first run.
Repository files alone cannot activate these settings.

## Automated checks

[Concord checks](../.github/workflows/checks.yml) runs on pull requests,
main pushes and manual dispatch. Ubuntu uses Temurin 21, the runner's
Maven, PowerShell and Docker, and Python 3.12. The backend launcher runs
the standalone Java tests before Maven, creates a temporary PostgreSQL 17
database and stops it on exit. The browser test is Windows release evidence
in this workflow. Scoring uses eight frozen cases and injected failures.
No model download, inference endpoint or deployment credentials are needed.

Run these from the root with Python 3.12 before pushing.

```sh
python scripts/check_artifacts.py
python -m unittest discover -s scripts -p test_check_artifacts.py -v
python -m unittest discover -s evaluation -p test_compare.py -v
```

The path check inspects the Git index including force-added files. It cannot
detect renamed secrets or weights inside allowed files. Inspect the staged
diff before committing. Never upload demo codes, logs or local screenshots.

## Local evidence · 17 December 2026

An empty Windows x64 working directory received the source files without
prior build output or Maven repository. Setup fetched Temurin 21.0.13.1+2,
Maven 3.9.11, Playwright 1.60.0 and Python packages. Docker could reuse
its PostgreSQL image. All seven document tests passed, including OCR.
The standalone offline suite passed both tests without model files.

The initial run still warned about Mockito self-attachment. After configuring
Surefire to load the managed Mockito agent at JVM startup, the Windows
rerun passed 67 spending checks, agreement and dinner checks, all five
HTTP tests including Chrome, and packaged proposal creation. The temporary
database stopped. JDK 26 Maven warnings and dynamic attachment warnings
were absent. The test JVM still warns about limited class sharing. Spring
logs the intentional rejection of a fractional amount in the negative test.

The [initial hosted Ubuntu run](https://github.com/atacancanturk/concord/actions/runs/50384976485)
passed. The main branch requires the GitHub Actions `verify` check for
non-admins. Check the outcome for the current revision before merging.

## Candidate checklist

- [ ] Record the revision, reviewer, previous working revision and scope.
- [ ] Verify the latest CI result and inspect the staged paths and diff.
- [ ] Follow the [Windows setup](../README.md) in an empty checkout. Check
      PDF and OCR, all nine HTTP and database tests including Chrome, and the packaged
      proposal on port 18081. Confirm the temporary database stops.
- [ ] Confirm a stale approval fails and an unserved order stays out of
      the draft. Review access, migration and subscription effects if relevant.
- [ ] Record skipped checks, warnings, unresolved risks and the release decision.
      Keep [pilot gates](DISCOVERY.md) separate from local test results.
- [ ] Rehearse rollback by building the previous working revision in a
      separate clean checkout and running the smoke check against a new
      disposable database. For persistent data require a tested restore
      or compatible migration plan before release.
