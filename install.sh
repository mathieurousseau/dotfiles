#!/usr/bin/env bash
# Deploy this repo with GNU Stow: the repo root is one package, symlinked into $HOME.
# Safe to re-run. Per-OS excludes go in the IGNORE list below.
set -euo pipefail
cd "$(dirname "$0")"

IGNORE=()
case "$(uname -s)" in
  Linux)  ;;
  Darwin) IGNORE=(--ignore='\.Xresources$' --ignore='\.xinitrc$' --ignore='\.tool-versions$') ;;
  *) echo "unsupported OS: $(uname -s)" >&2; exit 1 ;;
esac

# Replace manually-created links with stow-owned ones (rm is a no-op if stow owns them).
rm -f ~/.gemini/AGENTS.md ~/.claude/skills/ub-mode

# Per-user overlays: ~/.gitconfig includes users/default/gitconfig, then ~/.gitconfig.local
# which only exists for users that have users/<user>/gitconfig.
USER_NAME=$(whoami)
OVERLAY=~/.dotfiles/users/$USER_NAME/gitconfig
if [[ -f $OVERLAY ]]; then
  if [[ -e ~/.gitconfig.local && ! -L ~/.gitconfig.local ]]; then
    # A real local file on this host wins as-is; never clobber it.
    echo "keeping existing real ~/.gitconfig.local (skipped symlink)" >&2
  else
    ln -sfn $OVERLAY ~/.gitconfig.local
  fi
elif [[ -L ~/.gitconfig.local ]]; then
  rm ~/.gitconfig.local # only remove install-created symlinks, never real files
fi

stow --dotfiles --restow "${IGNORE[@]}" .

echo "stowed: user=$USER_NAME os=$(uname -s) packages from $(pwd)"
