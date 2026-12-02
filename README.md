# Software install

Package lists are layered per user/OS, same overlay idea as the envrc/gitconfig files:

- `users/default/software/<os>.txt` — core software every machine needs
- `users/<user>/software/<os>.txt` — user-specific additions (e.g. `users/mathieu/software/arch.txt`)

Install with (idempotent, skips what's already installed; on Arch, sync-DB names go
through pacman, the rest through paru/AUR; on macOS, `tap `/`cask ` prefixes are handled):

```
make install-software
```

Notes:
- `paru` must be bootstrapped manually on a fresh Arch box (AUR-helper chicken-and-egg).
- brew/pacman name map: `gh`→`github-cli`, `asdf`→`asdf-vm`, `font-hack-nerd-font`→`ttf-hack-nerd`.
  `gnu-sed`/`openssl@1.1` are brew-only (Arch ships GNU sed and openssl 3).
- Arch lists validated on mathieu's box 2026-12: dropped `k9s`, `nnn`, `hq` (not installed here)
  and `ydiff` (lives in `~/dev/bin`, not a package here). `zsh-completions` kept: it is the only
  provider of completions for `direnv`, `flutter`, `dart`, `emulator` (core tools self-complete).

# power level 10k

git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"

# oh my zsh plugins
git clone https://github.com/Aloxaf/fzf-tab ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/fzf-tab

# Bluetooth Logitech + Headset issue:

`sudo defaults write /Library/Preferences/com.apple.airport.bt.plist bluetoothCoexMgmt Hybrid`

## disabling it:
`sudo defaults delete /Library/Preferences/com.apple.airport.bt.plist bluetoothCoexMgmt`

# ARCH LINUX — Asus laptop only

## XORG touchpad config (specific to the Asus laptop, not this box)
/etc/X11/xorg.conf.d/30-touchpad.conf
