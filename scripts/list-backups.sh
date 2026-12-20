#!/usr/bin/env bash
#
# list-backups.sh — see what config backups you have on hand
#
# backup-config.sh drops timestamped tarballs into a folder and prunes the old
# ones; restore-config.sh reads the newest. This one is the "what do I actually
# have?" view: it lists every backup newest-first with its size, points out the
# newest one (the one restore-config.sh will use), and peeks at what it holds.
#
# It only reads — it never deletes or changes a backup.
#
# Usage:
#   bash scripts/list-backups.sh
#   BACKUP_DIR=~/Backups bash scripts/list-backups.sh
#
# It never touches a backup or downloads anything.

set -euo pipefail

# ---------- small helpers: consistent colored output ----------
info() { printf '\033[1;34m[info]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[done]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[skip]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; }

# Where the backups live; override with BACKUP_DIR if you keep them elsewhere.
BACKUP_DIR="${BACKUP_DIR:-$HOME/.desktop-tutorial-backups}"

# ---------- 1. Check the system ----------
if [ "$(uname)" != "Darwin" ]; then
  warn "This script targets macOS (detected: $(uname)); it may still work."
fi

# ---------- 2. Is there a backup folder? ----------
if [ ! -d "${BACKUP_DIR}" ]; then
  warn "No backup folder at ${BACKUP_DIR} yet."
  fail "Run 'bash scripts/backup-config.sh' first to make one."
  exit 0
fi

# ---------- 3. List the backups, newest first ----------
# The name is desktop-tutorial-YYYYMMDD-HHMMSS.tar.gz, so a name sort is a time
# sort. nullglob so an empty folder doesn't leave a literal glob behind.
shopt -s nullglob
backups=("${BACKUP_DIR}"/desktop-tutorial-*.tar.gz)
shopt -u nullglob

if [ "${#backups[@]}" -eq 0 ]; then
  warn "The folder ${BACKUP_DIR} is empty — no backups yet."
  fail "Run 'bash scripts/backup-config.sh' to make the first one."
  exit 0
fi

# Newest first: sort the names in reverse (the timestamp in the name makes a
# lexical sort a time sort).
sorted=()
while IFS= read -r line; do
  sorted+=("$line")
done < <(printf '%s\n' "${backups[@]}" | sort -r)

total="${#sorted[@]}"
newest="${sorted[0]}"
newest_name="$(basename "${newest}")"

info "Found ${total} backup(s) in ${BACKUP_DIR}, newest first:"
echo

for b in "${sorted[@]}"; do
  name="$(basename "${b}")"
  size="$(du -h "${b}" | cut -f1)"
  # Turn desktop-tutorial-YYYYMMDD-HHMMSS.tar.gz into a human time; fall back to
  # "(?)" if the name isn't the expected shape.
  stamp="${name#desktop-tutorial-}"
  stamp="${stamp%.tar.gz}"
  if [ "${#stamp}" -eq 15 ] && [ "${stamp:8:1}" = "-" ]; then
    when="${stamp:0:4}-${stamp:4:2}-${stamp:6:2} ${stamp:9:2}:${stamp:11:2}:${stamp:13:2}"
  else
    when="(?)"
  fi
  if [ "${b}" = "${newest}" ]; then
    printf '* %s   %s   %s\n' "${when}" "${size}" "${name}"
  else
    printf '  %s   %s   %s\n' "${when}" "${size}" "${name}"
  fi
done

echo

# A peek at what the newest backup holds (its manifest lists the files inside).
if tar -tzf "${newest}" 2>/dev/null | grep -q 'manifest.txt'; then
  info "Inside the newest one (${newest_name}):"
  tar -tzf "${newest}" 2>/dev/null | sed 's#^\./##' | grep -v '^$' \
    | while IFS= read -r entry; do
        printf '    - %s\n' "${entry}"
      done
fi

echo
ok "Newest: ${newest_name} — this is the one restore-config.sh will use."
echo "  Restore it:      bash scripts/restore-config.sh"
echo "  Prune old ones:  KEEP=5 bash scripts/backup-config.sh"
