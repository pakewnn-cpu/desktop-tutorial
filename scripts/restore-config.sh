#!/usr/bin/env bash
#
# restore-config.sh — put your local AI desktop config back from a backup
#
# backup-config.sh snapshots your git identity and Ollama settings into a
# timestamped tarball; this one is the other half of that story — it reads one
# of those tarballs and puts the config back, so a fresh machine (or a VM) is
# usable again in minutes instead of hours.
#
# By default it only shows what it *would* restore — it never touches anything.
# Add --apply to actually restore. Before it overwrites a file it first copies
# your current one aside to a timestamped .bak, so a restore is always
# reversible.
#
# Model weights are not in the backup (they are huge and re-pullable), so this
# script never restores or downloads them — re-pull with `ollama pull <model>`.
#
# Usage:
#   bash scripts/restore-config.sh                 # dry run: newest backup
#   bash scripts/restore-config.sh --apply         # restore the newest backup
#   bash scripts/restore-config.sh <archive>       # dry run for one tarball
#   bash scripts/restore-config.sh --apply <archive>
#
# It only reads a tarball and copies files back; it never pulls a model or
# changes any model.

set -euo pipefail

# ---------- small helpers: consistent colored output ----------
info() { printf '\033[1;34m[info]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[done]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[skip]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
Usage:
  bash scripts/restore-config.sh                 # dry run: newest backup
  bash scripts/restore-config.sh --apply         # restore the newest backup
  bash scripts/restore-config.sh <archive>       # dry run for one tarball
  bash scripts/restore-config.sh --apply <archive> # restore one tarball
EOF
}

# Where backups live; override with BACKUP_DIR if you keep them elsewhere.
BACKUP_DIR="${BACKUP_DIR:-$HOME/.desktop-tutorial-backups}"
# Where Ollama keeps its files; override with OLLAMA_HOME if you moved it.
OLLAMA_HOME="${OLLAMA_HOME:-$HOME/.ollama}"

# ---------- parse flags ----------
APPLY=0
ARCHIVE=""
for arg in "$@"; do
  case "${arg}" in
    --apply)   APPLY=1 ;;
    --dry-run) APPLY=0 ;;
    -h|--help) usage; exit 0 ;;
    --)        : ;;
    -*)        fail "Unknown flag: ${arg}"; exit 2 ;;
    *)         ARCHIVE="${arg}" ;;
  esac
done

# ---------- 1. Check the system ----------
if [ "$(uname)" != "Darwin" ]; then
  warn "This script targets macOS (detected: $(uname)); it may still work."
fi

# ---------- 2. Find the archive to restore ----------
if [ -n "${ARCHIVE}" ]; then
  if [ ! -f "${ARCHIVE}" ]; then
    fail "No such backup: ${ARCHIVE}"
    fail "Run backup-config.sh first, or pass a path to an existing tarball."
    exit 1
  fi
  info "Restoring from the archive you named: ${ARCHIVE}"
else
  # No path given: use the newest backup in BACKUP_DIR.
  ARCHIVE="$(ls -1t "${BACKUP_DIR}"/desktop-tutorial-*.tar.gz 2>/dev/null | head -n 1 || true)"
  if [ -z "${ARCHIVE}" ]; then
    warn "No backup found in ${BACKUP_DIR}."
    warn "Run backup-config.sh first to create one."
    exit 0
  fi
  info "Newest backup: ${ARCHIVE}"
fi

# ---------- 3. Extract to a staging folder (never the real paths yet) ----------
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT
if ! tar -xzf "${ARCHIVE}" -C "${STAGE_DIR}" 2>/dev/null; then
  fail "Could not read the archive — it may be corrupt."
  exit 1
fi

# ---------- 4. Show what the archive holds ----------
echo
info "Contents of ${ARCHIVE}:"
tar -tzf "${ARCHIVE}" 2>/dev/null | sed 's#^#  #' || true
if [ -f "${STAGE_DIR}/manifest.txt" ]; then
  echo
  info "Manifest:"
  sed 's#^#  #' "${STAGE_DIR}/manifest.txt"
fi

# ---------- 5. Work out what would be restored ----------
have_git=0
have_ollama=0
[ -f "${STAGE_DIR}/.gitconfig" ] && have_git=1
# Ollama config is a folder: a copy of OLLAMA_HOME minus the big models/ dir.
if [ -d "${STAGE_DIR}/ollama" ] && [ -n "$(ls -A "${STAGE_DIR}/ollama" 2>/dev/null || true)" ]; then
  have_ollama=1
fi

if [ "${have_git}" -eq 0 ] && [ "${have_ollama}" -eq 0 ]; then
  warn "The archive has nothing this script knows how to restore."
  exit 0
fi

echo
info "This would restore:"
if [ "${have_git}" -eq 1 ]; then
  info "  git identity  ->  ${HOME}/.gitconfig"
fi
if [ "${have_ollama}" -eq 1 ]; then
  info "  Ollama config ->  ${OLLAMA_HOME}/  (model weights excluded)"
fi

# ---------- 6. Dry run by default ----------
if [ "${APPLY}" -eq 0 ]; then
  echo
  info "Dry run — nothing was changed."
  info "To actually restore, run it again with --apply:"
  printf '  bash scripts/restore-config.sh --apply %s\n' "${ARCHIVE}"
  exit 0
fi

# ---------- 7. Restore, backing up the current files first ----------
STAMP="$(date '+%Y%m%d-%H%M%S')"
restored=0

# 7a. git identity — back up the current one so this is reversible.
if [ "${have_git}" -eq 1 ]; then
  if [ -f "${HOME}/.gitconfig" ]; then
    cp -p "${HOME}/.gitconfig" "${HOME}/.gitconfig.bak.${STAMP}"
    ok "Backed up current .gitconfig -> .gitconfig.bak.${STAMP}"
  fi
  cp -p "${STAGE_DIR}/.gitconfig" "${HOME}/.gitconfig"
  ok "Restored git identity -> ${HOME}/.gitconfig"
  restored=1
fi

# 7b. Ollama config — back up the current config (excluding models/) first.
if [ "${have_ollama}" -eq 1 ]; then
  mkdir -p "${OLLAMA_HOME}"
  if [ -n "$(ls -A "${OLLAMA_HOME}" 2>/dev/null || true)" ]; then
    bak="${OLLAMA_HOME}.bak.${STAMP}"
    mkdir -p "${bak}"
    # Copy the current config, but skip the big models/ folder.
    for item in "${OLLAMA_HOME}"/*; do
      [ -e "${item}" ] || continue
      base="$(basename "${item}")"
      [ "${base}" = "models" ] && continue
      cp -R "${item}" "${bak}/" 2>/dev/null || true
    done
    ok "Backed up current Ollama config -> ${bak} (models excluded)"
  fi
  # Put the backed-up config back, one top-level item at a time.
  for item in "${STAGE_DIR}/ollama"/*; do
    [ -e "${item}" ] || continue
    base="$(basename "${item}")"
    cp -R "${item}" "${OLLAMA_HOME}/${base}"
  done
  ok "Restored Ollama config -> ${OLLAMA_HOME}/"
  restored=1
fi

# ---------- 8. Wrap up ----------
echo
if [ "${restored}" -eq 1 ]; then
  ok "Done. Config restored from ${ARCHIVE}."
  echo "  Model weights are not included — re-pull with:  ollama pull <model>"
else
  warn "Nothing was restored."
fi
