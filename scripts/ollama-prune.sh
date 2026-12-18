#!/usr/bin/env bash
#
# ollama-prune.sh — reclaim disk from Ollama models you no longer use
#
# ollama-disk.sh shows how much your model library is eating; this one shows how
# much you can give back. It lists every model with its size, then prints the
# exact `ollama rm` command to free the space. By default it only reports — it
# never deletes anything. Add --apply to actually remove, and pass a model name
# to remove just that one instead of the whole library.
#
# It measures the freed space with the same `du` ollama-disk.sh uses, so the
# "before / after / freed" numbers line up with that script.
#
# Usage:
#   bash scripts/ollama-prune.sh                 # dry run: show what would be freed
#   bash scripts/ollama-prune.sh --apply         # remove every model, then re-measure
#   bash scripts/ollama-prune.sh qwen2.5:7b      # dry run for one model
#   bash scripts/ollama-prune.sh --apply qwen2.5:7b
#
# It only talks to the Ollama CLI and runs `ollama rm` when you ask it to; it
# never pulls or changes any model.

set -euo pipefail

# ---------- small helpers: consistent colored output ----------
info() { printf '\033[1;34m[info]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[done]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[skip]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
Usage:
  bash scripts/ollama-prune.sh                 # dry run: show what would be freed
  bash scripts/ollama-prune.sh --apply         # remove every model, then re-measure
  bash scripts/ollama-prune.sh <model>         # dry run for one model
  bash scripts/ollama-prune.sh --apply <model> # remove just that model
EOF
}

# Where Ollama keeps its files; override with OLLAMA_HOME if you moved it.
OLLAMA_HOME="${OLLAMA_HOME:-$HOME/.ollama}"
MODELS_DIR="${OLLAMA_HOME}/models"
# Where Ollama listens; the `ollama` CLI reads this itself, so export it.
OLLAMA_HOST="${OLLAMA_HOST:-http://127.0.0.1:11434}"
export OLLAMA_HOST

# ---------- parse flags ----------
APPLY=0
TARGET_LIST=""
for arg in "$@"; do
  case "${arg}" in
    --apply)   APPLY=1 ;;
    --dry-run) APPLY=0 ;;
    -h|--help) usage; exit 0 ;;
    --)        : ;;
    -*)        fail "Unknown flag: ${arg}"; exit 2 ;;
    *)         TARGET_LIST="${TARGET_LIST} ${arg}" ;;
  esac
done
# Trim the leading space the loop leaves behind.
TARGET_LIST="${TARGET_LIST# }"

# ---------- 1. Check the system ----------
if [ "$(uname)" != "Darwin" ]; then
  warn "This script targets macOS (detected: $(uname)); it may still work."
fi

# ---------- 2. We need the ollama command ----------
if ! command -v ollama >/dev/null 2>&1; then
  fail "The 'ollama' command isn't on your PATH."
  fail "Install Ollama first (https://ollama.com/download), or run setup.sh."
  exit 1
fi

# ---------- 3. Find the model library (follow the symlink) ----------
# I keep models on an external drive, so MODELS_DIR is often a symlink. Resolve
# it to the real path so `du` measures the actual folder, not the link.
if [ -L "${MODELS_DIR}" ]; then
  REAL_DIR="$(cd "${MODELS_DIR}" 2>/dev/null && pwd -P)" || REAL_DIR=""
else
  REAL_DIR="${MODELS_DIR}"
fi

if [ -z "${REAL_DIR}" ] || [ ! -d "${REAL_DIR}" ]; then
  warn "Can't reach the model library at ${MODELS_DIR}."
  warn "Have you pulled a model yet? (ollama pull <model>)"
  exit 0
fi
info "Model library lives at ${REAL_DIR}"

# ---------- 4. List the models that are actually on disk ----------
# `ollama list` reads the local manifest, so it works even when the server is
# down. Column 1 is "name:tag"; the header and blank lines are skipped.
all_names="$(ollama list 2>/dev/null | awk 'NR>1 && NF {print $1}' || true)"
if [ -z "${all_names}" ]; then
  warn "Your model library is empty — nothing to prune."
  exit 0
fi
model_count="$(printf '%s\n' "${all_names}" | grep -c .)"

# ---------- 5. Work out which models to remove ----------
if [ -z "${TARGET_LIST}" ]; then
  # No model named: the whole library. Join the newline list into one line.
  remove_list="$(printf '%s' "${all_names}" | tr '\n' ' ')"
  remove_list="${remove_list% }"
  info "No model named — this would remove every model (${model_count} of them)."
else
  remove_list=""
  for t in ${TARGET_LIST}; do
    if printf '%s\n' "${all_names}" | grep -qxF -- "${t}"; then
      remove_list="${remove_list} ${t}"
    else
      warn "Model ${t} isn't in your library — skipping it."
    fi
  done
  remove_list="${remove_list# }"
fi

if [ -z "${remove_list}" ]; then
  warn "Nothing matched — no models to remove."
  exit 0
fi

# ---------- 6. Show what would be removed ----------
echo
info "Models in your library:"
ollama list 2>/dev/null || true
echo
info "Would remove: ${remove_list}"

# ---------- 7. Dry run by default ----------
if [ "${APPLY}" -eq 0 ]; then
  echo
  info "Dry run — nothing was removed."
  info "To actually free this space, run it again with --apply:"
  printf '  ollama rm %s\n' "${remove_list}"
  exit 0
fi

# ---------- 8. Measure the library before removing ----------
measure_kb() { du -sk "${REAL_DIR}" 2>/dev/null | cut -f1; }
human() {
  # Turn a count of 1024-byte blocks into a human string (GB / MB / KB).
  awk -v kb="$1" 'BEGIN {
    if (kb >= 1073741824) printf "%.1f GB", kb / 1073741824;
    else if (kb >= 1048576) printf "%.1f MB", kb / 1048576;
    else printf "%d KB", kb;
  }'
}
before_kb="$(measure_kb || true)"
before_kb="${before_kb:-0}"
before_human="$(human "${before_kb}")"

# ---------- 9. Remove the model(s) ----------
# Model names never contain spaces, so splitting the list is intentional.
info "Removing: ${remove_list}"
# shellcheck disable-next-line=SC2086
if ollama rm ${remove_list} 2>/dev/null; then
  ok "Removed the model(s) above."
else
  fail "ollama rm reported an error — check the model names and try again."
  exit 1
fi

# ---------- 10. Measure the library after, and report what we freed ----------
after_kb="$(measure_kb || true)"
after_kb="${after_kb:-0}"
after_human="$(human "${after_kb}")"
freed_kb=$(( before_kb - after_kb ))
freed_human="$(human "${freed_kb}")"
echo
if [ "${freed_kb}" -gt 0 ]; then
  ok "Freed ${freed_human} (${before_human} → ${after_human})."
else
  warn "Disk usage didn't drop (${before_human} → ${after_human})."
  warn "Ollama can keep layers shared between models, so some space stays."
fi
