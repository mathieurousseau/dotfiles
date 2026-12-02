#!/usr/bin/env bash
# Install the layered software lists, same overlay idea as the envrc/gitconfig ones:
#   users/default/software/<os>.txt, then users/$USER/software/<os>.txt
# Safe to re-run: installed packages are skipped. On Arch, names found in the sync
# DB go through pacman; the rest fall back to paru (AUR).
set -euo pipefail
cd "$(dirname "$0")"

case "$(uname -s)" in
  Linux)  OS=arch ;;
  Darwin) OS=macos ;;
  *) echo "unsupported OS: $(uname -s)" >&2; exit 1 ;;
esac
USER_NAME=$(whoami)

lists=()
for l in "users/default/software/$OS.txt" "users/$USER_NAME/software/$OS.txt"; do
  [[ -f $l ]] && lists+=("$l")
done
(( ${#lists[@]} )) || { echo "no software lists under users/*/software/" >&2; exit 1; }
echo "software lists: ${lists[*]}"

# Entries: one package per line; '#' starts a comment; optional 'tap '/'cask ' prefix (brew only).
mapfile -t entries < <(sed 's/\s*#.*//' "${lists[@]}" | sed '/^\s*$/d' | sort -u)

case $OS in
  arch)
    repo=() aur=()
    for p in "${entries[@]}"; do
      pacman -Qi "$p" &>/dev/null && continue
      if pacman -Sqs --quiet "^${p}$" | grep -qx "$p"; then repo+=("$p"); else aur+=("$p"); fi
    done
    echo "arch: pacman=${repo[*]:-none} paru(AUR)=${aur[*]:-none}"
    if (( ${#repo[@]} )); then sudo pacman -S --needed "${repo[@]}"; fi
    if (( ${#aur[@]} ));  then paru -S --needed "${aur[@]}"; fi
    ;;
  macos)
    taps=() pkgs=() casks=()
    for e in "${entries[@]}"; do
      case $e in
        tap\ *)  taps+=("${e#tap }") ;;
        cask\ *) casks+=("${e#cask }") ;;
        *)       pkgs+=("$e") ;;
      esac
    done
    if (( ${#taps[@]} ));  then for t in "${taps[@]}"; do brew tap "$t"; done; fi
    if (( ${#pkgs[@]} ));  then brew install "${pkgs[@]}"; fi
    if (( ${#casks[@]} )); then brew install --cask "${casks[@]}"; fi
    ;;
esac
