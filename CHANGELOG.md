# Changelog

Hand-written, grouped under **Feature** / **Bug fix** / **Improvement**. Newest first.

## [Unreleased]

## 1.1.0 - 2026-12-07

### Feature

- New **Remote** page with CPU and RAM rings for a Linux machine reached over SSH (#13). Pick the machine in the right-click menu under **Remote host** (the `Host` aliases of `~/.ssh/config`). It uses the system `ssh` with your own keys and agent over one shared connection, and shows a status (no host, connecting, offline, auth failed, timed out) instead of stale numbers.

## 1.0.1 - 2026-12-07

### Improvement

- Added a GitHub Actions workflow that builds the app (`swift build -c release`) on every pull request and push to `main`. A PR labelled `ci-blocked` skips it.
- Added `CLAUDE.md`, `CHANGELOG.md` and `ROADMAP.md` for the shared release workflow.
