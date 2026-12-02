#!/usr/bin/env bash
# Prepare a fresh checkout or git worktree of platelog for agent work.
set -euo pipefail

# Clear git hook env vars (including GIT_EXEC_PATH, which npx skills rejects).
for var in $(compgen -v GIT_ || true); do
  unset "$var"
done

# Ensure uv and Homebrew tools are on PATH when invoked from GUI apps like Orca.
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"

PROJECT_ROOT="$(cd "${1:-$(git rev-parse --show-toplevel)}" && pwd -P)"
cd "$PROJECT_ROOT"

BMAD_REPO="https://github.com/bmad-code-org/BMAD-METHOD/tree/dev/skills"
BMAD_MODULES=(core-tools method)
BMAD_AGENTS=(claude-code codex)

for module in "${BMAD_MODULES[@]}"; do
  echo "skills: installing $module from $BMAD_REPO/$module"
  npx --yes skills add "$BMAD_REPO/$module" \
    --skill '*' \
    --agent "${BMAD_AGENTS[@]}" \
    --yes
done

SETUP_PY="$PROJECT_ROOT/.agents/skills/bmad/scripts/setup.py"
if [[ ! -f "$SETUP_PY" ]]; then
  echo "error: missing $SETUP_PY after skill install" >&2
  exit 1
fi

REPORT="$(PYTHONDONTWRITEBYTECODE=1 uv run "$SETUP_PY" \
  --project-root "$PROJECT_ROOT" \
  --skill "$PROJECT_ROOT/.agents/skills/bmad" \
  --root "$PROJECT_ROOT/.agents/skills")"

if [[ "$REPORT" != *'"problems": []'* || "$REPORT" != *'"unmet_requirements": []'* ]]; then
  echo "bmad setup reported issues:" >&2
  echo "$REPORT" >&2
  exit 1
fi
echo "bmad: setup complete"

# In a linked worktree, copy untracked personal config (*.user.toml) from the main checkout.
MAIN_ROOT="$(git worktree list --porcelain | awk '/^worktree / { sub(/^worktree /, ""); print; exit }')"
if [[ -n "$MAIN_ROOT" ]]; then
  MAIN_ROOT="$(cd "$MAIN_ROOT" && pwd -P)"
fi
if [[ -n "$MAIN_ROOT" && "$MAIN_ROOT" != "$PROJECT_ROOT" ]]; then
  mkdir -p "$PROJECT_ROOT/_bmad/custom"
  shopt -s nullglob
  for src in "$MAIN_ROOT"/_bmad/custom/*.user.toml; do
    dst="$PROJECT_ROOT/_bmad/custom/$(basename "$src")"
    if [[ ! -e "$dst" ]]; then
      cp "$src" "$dst"
      echo "bmad: copied $(basename "$src") from main worktree"
    fi
  done
  shopt -u nullglob
fi

if [[ "$(git config --get core.hooksPath || true)" != ".githooks" ]]; then
  git config core.hooksPath .githooks
fi

marker="$(git rev-parse --git-path worktree-setup-done)"
mkdir -p "$(dirname "$marker")"
touch "$marker"
