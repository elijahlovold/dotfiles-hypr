# dotfiles-hypr

hyprland + quickshell desktop configuration and supporting scripts.

## Contents

- `hypr/` — hyprland configuration
- `quickshell/` — quickshell configuration
- `scripts/` — hyprland-specific utilities (`hypr-theme` re-themes from a wallpaper; needs `wallpal` (~/repos/wallpal) on PATH)
- `systemd/` — user units, linked into `~/.config/systemd/user` (`phonon-stt.service`: the Phonon-2 speech-to-text server behind `hypr-dictate`, Super+B held)
- `setup` — installs the configuration via symlinks

## Setup

From the module directory:

```sh
./setup
```

The setup uses `$XDG_CONFIG_HOME`, falling back to `~/.config`, and installs executable scripts into `~/.local/bin`.

The module is intended to be used as a submodule of the main dotfiles repository, but can also be installed independently.
