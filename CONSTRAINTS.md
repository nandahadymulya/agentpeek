# Constraints: guardrails and guidelines

AgentPeek is a native macOS app that shows what is left of your AI plans. The checks run in GitHub Actions and on your Mac.

## Guardrails

### Must

`./check.sh` runs all of these checks, except the check for secrets. GitHub Actions uses the same script. It builds the app, so it replaces the `AgentPeek.app` in this folder.

- **The shell scripts are clean:** `shellcheck build.sh check.sh install.sh Tests/install-test.sh`, in the CI job `scripts`.
- **The Swift layout is correct:** `swift format lint --strict --recursive Package.swift Sources Tests`, in the CI job `app`.
- **The app tests pass:** `swift test`, in the CI job `app`.
- **The installer tests pass:** `Tests/install-test.sh`, in the CI job `app`.
- **The app is 700 KB or less on disk:** `./build.sh`, then `du -sk AgentPeek.app`, in the CI job `app`.
- **No commit holds a secret:** gitleaks. The CI job `scan` checks the full history, and the `pre-commit` hook checks the new commit.

GitHub Actions does not run these checks when a pull request changes only Markdown files.

### Won't

- Weaken this file to make a change pass.
- Move, delete or reuse a `v*` tag: the tag ruleset on GitHub refuses to move or delete one.
- Release a commit that is not on `main`: a step in `.github/workflows/release.yml` refuses it.

## Guidelines

### Should

- **Keep logins private:** the app does not use or keep a login token. It asks the installed tools for their usage.
- **Cost the user nothing:** a check does not use a model turn.
- **Stay off the network:** the app itself makes no network call. Only the installed tools do.
- **Keep the installer compatible:** `install.sh` works with the latest released zip, because users get it from `main` after each merge.
  - Keep the names `AgentPeek.zip` and `AgentPeek.zip.sha256`, and the bundle identifier `local.agentpeek.app`.
- **Keep the menu bar small:** a check and the panel run in their own processes, which end after use.
  - If you change this, measure the memory with `footprint` and update the numbers in the README.
