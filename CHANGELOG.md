# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Added a backup-check script (`scripts/check-backup.sh`) that answers "do I still need to back up?": it compares the newest backup in `BACKUP_DIR` against the config it protects (git identity + Ollama settings, model weights excluded) and warns — with exit 1 — when the config changed after the newest backup. It only reads; never makes, deletes, or changes a backup.
- Added a backup-listing script (`scripts/list-backups.sh`) that shows every config backup newest first with its size and a human-readable time, marks the one `restore-config.sh` will use, and peeks at what it holds; it only reads, never deletes or changes a backup.
- Added a config-restore script (`scripts/restore-config.sh`) that reads a backup made by `backup-config.sh` and puts your git identity and Ollama settings back; it dry-runs by default and, with `--apply`, backs up anything it would overwrite so a restore is always reversible. Model weights are never restored.
- Added a disk-reclaim script (`scripts/ollama-prune.sh`) that lists your models, prints the exact `ollama rm` command to free the space, and — with `--apply` — removes them and reports the freed space; it dry-runs by default so it never deletes anything you didn’t ask for.
- Added a FAQ entry for when the desktop app can't reach the local model even though `curl http://localhost:11434` works (`docs/05-faq.md`).
- Added a disk-usage script (`scripts/ollama-disk.sh`) that reports the total model-library size, free space, and a per-model breakdown, largest first.
- Added a FAQ entry for when the first `git push` asks for a password or fails with `Permission denied (publickey)` (`docs/05-faq.md`).
- Added a FAQ entry for when a large local model feels slow because it keeps unloading between requests (`docs/05-faq.md`).
- Added a FAQ entry for when the local model is unreachable after a reboot (`docs/05-faq.md`).
- Added a FAQ entry for when the desktop assistant cannot use the network even though a VPN is on (`docs/05-faq.md`).
- Added a one-click config backup script (`scripts/backup-config.sh`) that snapshots your git identity and Ollama settings into a timestamped tarball, excluding model weights.
- Added a real terminal screenshot of `ollama list` to the local-models guide (`docs/images/ollama-list.png`) so the step is easier to follow.
- Added a "command not found" entry to the FAQ (`docs/05-faq.md`) for the common case where the `ollama` command is missing right after install.
- Added a terminal screenshot of `check-model.sh` to the Codex desktop guide (`docs/images/check-model.png`) so the "connect the local model" step is easier to follow.
- Added a terminal screenshot of `git log --oneline` to the AI-workflow guide (`docs/images/git-log.png`) so the "commit in small steps" point is easier to follow.
- Added a FAQ entry for when `check-model.sh` reports the model offline even though `ollama list` shows it (`docs/05-faq.md`).
- Added a terminal screenshot of the environment checks (`docs/images/env-setup.png`) so the "foundation done" step in the setup guide is easier to follow.

## [0.1.0] - 2026-11-10

### Added
- Initialized the repo and replaced the default GitHub README.
- Added the Mac AI desktop setup tutorial (`docs/`).
- Added a one-command install script (`scripts/setup.sh`).
- Added the MIT license and `.gitignore`.
- Added a CI check (`.github/workflows/ci.yml`).
- Added a contribution guide (`CONTRIBUTING.md`) for issues and pull requests.
- Added a FAQ (`docs/05-faq.md`) and filled in the "Requirements" and "FAQ"
  sections of the README.
- Added a health-check script (`scripts/check-model.sh`) to verify the local model is online.

### Changed
- Wrote all tutorial and project docs in English and tidied the layout.
