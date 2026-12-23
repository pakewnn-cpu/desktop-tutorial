#!/usr/bin/env bash
#
# check-backup.sh — is your config backed up, and is the newest backup current?
#
# backup-config.sh makes a timestamped backup, list-backups.sh shows what's on
# hand, and restore-config.sh puts it back. This one is the "do I still need to
# back up?" reminder: it compares the newest backup against the config it
# protects (your git identity and your Ollama settings), so if you changed
# something since the last backup it tells you to run backup-config.sh again.
#
# It only reads — it never makes, deletes, or changes a backup.
#
# Usage:
#   bash scripts/check-backup.sh
#   BACKUP_DIR=~/Backups bash scripts/check-backup.sh
#   OLLAMA_HOME=~/.ollama bash scripts/check-backup.sh
#
# Exit: 0 when there is a backup and it is current (or there is nothing to
# compare); 1 when there is no backup, or the config changed after the newest
# one. That makes it handy in a pipeline:  check-backup.sh || backup-config.sh

set -euo pipefail

# ---------- small helpers: consistent colored output ----------
info() { printf '\033[1;34m[info]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[done]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[skip]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; }

# Where the backups live; override with BACKUP_DIR if you keep them elsewhere.
BACKUP_DIR="${BACKUP_DIR:-$HOME/.desktop-tutorial-backups}"
# Where Ollama keeps its files; override with OLLAMA_HOME if you moved it.
OLLAMA_HOME="${OLLAMA_HOME:-$HOME/.ollama}"

# nullglob so an empty (or missing) folder yields an empty list instead of a
# literal glob string.
shopt -s nullglob

# ---------- 1. Check the system ----------
if [ "$(uname)" != "Darwin" ]; then
  warn "This script targets macOS (detected: $(uname)); it may still work."
fi

# ---------- 2. Find the newest backup ----------
# The name is desktop-tutorial-YYYYMMDD-HHMMSS.tar.gz, so a name sort is a time
# sort.
backups=("${BACKUP_DIR}"/desktop-tutorial-*.tar.gz)

if [ "${#backups[@]}" -eq 0 ]; then
  warn "No backups found in ${BACKUP_DIR}."
  fail "Back up your config first:  bash scripts/backup-config.sh"
  exit 1
fi

# Newest first: sort the names in reverse and take the first.
newest="$(printf '%s\n' "${backups[@]}" | sort -r | head -n1)"
newest_name="$(basename "${newest}")"

# Turn desktop-tutorial-YYYYMMDD-HHMMSS.tar.gz into a human time; fall back to
# "(?)" if the name isn't the expected shape (the same trick as list-backups.sh).
stamp="${newest_name#desktop-tutorial-}"
stamp="${stamp%.tar.gz}"
if [ "${#stamp}" -eq 15 ] && [ "${stamp:8:1}" = "-" ]; then
  backup_when="${stamp:0:4}-${stamp:4:2}-${stamp:6:2} ${stamp:9:2}:${stamp:11:2}:${stamp:13:2}"
else
  backup_when="(?)"
fi

# ---------- 3. Find the newest thing the backup protects ----------
# backup-config.sh copies ~/.gitconfig and the non-model files under OLLAMA_HOME,
# so those are the sources whose "last changed" time we compare against.
newest_src=""
newest_src_mtime=0
consider() {
  # $1 = a path; remember it if it is newer than what we have seen so far.
  p="$1"
  m="$(stat -f %m "${p}" 2>/dev/null || echo 0)"
  if [ "${m}" -gt "${newest_src_mtime}" ]; then
    newest_src_mtime="${m}"
    newest_src="${p}"
  fi
}

if [ -f "${HOME}/.gitconfig" ]; then
  consider "${HOME}/.gitconfig"
fi
if [ -d "${OLLAMA_HOME}" ]; then
  for item in "${OLLAMA_HOME}"/*; do
    [ -e "${item}" ] || continue
    base="$(basename "${item}")"
    # Model weights are huge and re-pullable, so they are not part of the config
    # the backup protects — skip them, just like backup-config.sh does.
    [ "${base}" = "models" ] && continue
    consider "${item}"
  done
fi

if [ -z "${newest_src}" ]; then
  info "No config files found to compare (no ~/.gitconfig, nothing under ${OLLAMA_HOME})."
  ok "Nothing to check — but run 'bash scripts/backup-config.sh' to make a backup."
  exit 0
fi

# ---------- 4. Compare the newest change against the newest backup ----------
backup_mtime="$(stat -f %m "${newest}" 2>/dev/null || echo 0)"

# A readable time for the source's mtime; fall back to the raw epoch if this
# platform's date can't do -r.
src_when="$(date -r "${newest_src_mtime}" '+%Y-%m-%d %H:%M' 2>/dev/null || printf '%s' "${newest_src_mtime}")"

echo
info "Newest backup:  ${newest_name}   (${backup_when})"
info "Newest change:  ${newest_src}   (${src_when})"
echo

if [ "${newest_src_mtime}" -gt "${backup_mtime}" ]; then
  warn "Your config changed after the newest backup."
  warn "Back it up again:  bash scripts/backup-config.sh"
  exit 1
fi

ok "Your config is backed up — the newest backup is current."
echo "  Restore it:        bash scripts/restore-config.sh"
echo "  List all of them:  bash scripts/list-backups.sh"
exit 0
