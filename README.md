# AXTRACK build-tests

Public deterministic execution provider for AXTRACK repositories.

## Golden execution rule

Portable deterministic repository validation runs here, not on private GitHub-hosted Actions.

ChatGPT must submit a build-test request by creating an issue in this repository with the exact source commit SHA and an allowlisted profile. The default-branch workflow validates the actor, repository, SHA and profile before checking out private source with the read-only `AXTRACK_TEST_SOURCE_TOKEN` (with `CODEX_TEST_SOURCE_TOKEN` retained only as a temporary migration fallback).

Example request:

```text
Title: [build-test] kb-technical-architecture full <short-sha>

source_repository: AXTRACK/kb-technical-architecture
source_sha: <40-character commit SHA>
profile: full
```

The issue is only a request envelope. Private source is never copied into public git history. The workflow reports PASS/FAIL with the exact source SHA and closes the request.

## Security

- The workflow definition and request policy are loaded from trusted `main`.
- Only allowlisted actors, source repositories and profiles are accepted.
- Checkout credentials are used only by `actions/checkout` and are not persisted.
- `AXTRACK_TEST_SOURCE_TOKEN` is the canonical source-read secret. Use a fine-grained token owned by `AXTRACK`, grant repository access to every private source repository that the execution profiles allow, and grant only **Contents: Read-only** (plus GitHub's implicit Metadata read). `CODEX_TEST_SOURCE_TOKEN` remains a temporary compatibility fallback during migration.
- Private `AXTRACK/fo-cockpit` is the scoped exception: `fo-cockpit-unit` requires `FO_COCKPIT_TEST_SOURCE_TOKEN` with repository access **only** to `AXTRACK/fo-cockpit` and **Contents: Read-only** (plus implicit Metadata). It must never fall back to either shared token. The known source tests run in an unprivileged, offline, digest-pinned Node 24 container with read-only source, no credentials or Docker socket, and no content-bearing logs, caches or artifact uploads. The issue receipt exposes only the standard source SHA/profile/run/result. The CI gate does not validate deployment or authenticate to a live Cockpit.
- The `chatgpt-harness` profile uses `ubuntu-latest`; Technical Architect `full` validation stays on `windows-latest` because its contract includes Windows reproducibility.
- The requested source SHA must be an exact 40-character commit identity.
- Request text cannot select an arbitrary runner.

`.github/workflows/remote-private.yml` remains a low-level manual dispatch surface. ChatGPT automation must use the issue-based request contract above.

## Repository maintenance

Authorized AXTRACK maintainers follow the current [unified repository maintenance contract](https://github.com/AXTRACK/Codex/blob/main/ChatGPT/ProjectReferences/_SYSTEM_GITHUB_WORKFLOW.md#unified-repository-maintenance) (internal access required). Reconcile confirmed request/result contract documentation and relevant issues. Do not broaden actor/repository/profile allowlists, expose private artifacts, change credentials or dispatch arbitrary jobs as routine maintenance. Preserve branch protection and required checks.
