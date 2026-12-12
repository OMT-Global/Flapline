# Validation

Run `bash scripts/ci/run-fast-checks.sh` from the repository root. On a Mac with
Xcode, this also builds the universal saver and compiles each `Tests/*.swift`
file separately with the application sources. Give each suite its own `@main`
entry point and use failing assertions or a nonzero exit on regression.

On Windows use `./Windows/build.ps1 -Runtime win-x64` and
`./Windows/build.ps1 -Runtime win-arm64` from PowerShell. Both run the core
test executable. CI compares each packaged saver to its executable. Interactive
preview, display placement and actual Arm64 execution still need a Windows host.

PR changes to `Tests/` or Mac sources run macOS validation, and changes under
`Windows/` run Windows validation. CI changes and nightly runs cover both.
Platform checks run on drafts too. The trusted macOS workflow is pinned separately.

## Recover missed nightly runs

From the intended checkout, verify the target with `gh repo view`. Run
`python3 scripts/ci/nightly-health.py` locally with an authenticated GitHub CLI.
The default check is read-only. It checks workflow state and at most one
scheduled run on the default branch. Each CLI call times out after 20 seconds.

- Exit 0 means the workflow is active and the latest scheduled run succeeded
  within 48 hours.
- Exit 1 means disabled, missing, pending, failed, stale or awaiting verification.
- Exit 2 means the check could not establish status. Check GitHub CLI access.

If GitHub reports `disabled_inactivity` and a maintainer authorizes recovery,
run `python3 scripts/ci/nightly-health.py --enable` once. It targets only
Extended Validation, checks the state again, then exits 1 pending verification.
It leaves manually disabled workflows alone. No run is dispatched.

After the next 07:00 UTC schedule, repeat the read-only check. Verify the linked
run was created after recovery and includes the expected platform jobs. Record
that run on the recovery issue before closing it. A manual run cannot establish
that the schedule is working.
