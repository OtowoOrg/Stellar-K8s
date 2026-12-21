# Artifact Cleanup

CI uploads workflow artifacts (test reports, logs, benchmark output) on every run. The
[Artifact Cleanup](https://github.com/OtowoOrg/Stellar-K8s/blob/main/.github/workflows/artifact-cleanup.yml)
workflow deletes the ones older than 30 days so storage does not grow without bound. It runs
every Monday at 08:00 UTC and can be started by hand.

## What is kept

An artifact is deleted only if **none** of these hold:

| Rule | Keeps |
|---|---|
| Young | Anything created in the last 30 days (`RETENTION_DAYS`). |
| Already expired | Left for GitHub to reclaim. |
| Essential name | Names matching `ESSENTIAL_NAME_REGEX`: `helm-chart*`, `stellar-operator-*`, `sbom-*`, `security-sbom-*`, `build-release`, `build-rebuild`, `reproducibility-audit`, `license-inventory`. |
| Essential workflow | Artifacts from the workflows in `EXCLUDED_WORKFLOW_PATHS` (release, helm-release, provenance, security audit/review, dependency review, load test, advanced k8s compat). |
| Unknown origin | If the originating run or workflow path cannot be resolved, the artifact is kept. |

Only this repository (`$GITHUB_REPOSITORY`) is touched, and the job holds just the
`actions: write` permission. If listing fails, nothing is deleted. Individual deletion failures
are logged as warnings and fail the job once the pass completes.

## Verify before relying on it

1. Run the workflow from the **Actions** tab (*Run workflow*). Manual runs default to
   **dry run**, which logs `WOULD DELETE` for each selected artifact and deletes nothing.
2. Check the log: every line is `KEEP`/`SKIP`/`DELETE`/`WOULD DELETE` with name, id, age and
   workflow, followed by a summary (scanned, deleted, kept young/essential/unknown, failures).
   With no eligible artifacts the summary shows `Deleted: 0`.
3. Untick *dry_run* to delete for real. Scheduled runs always delete.

To protect another artifact, add its name pattern or producing workflow to the lists in the
workflow file. Related: [Registry Pruning](registry-pruning.md).
