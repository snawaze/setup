# Desktop themes

At the end of `setup.sh` you are asked whether to install a desktop theme.
Every folder in `themes/` that has a `theme.conf` appears in that list,
if it supports the running OS.

## Adding a new theme

Create a folder `themes/<theme-name>/` with three files:

**theme.conf**
```bash
NAME="My Theme"
DESCRIPTION="One line shown in the menu"
SUPPORTS="zorin:16 zorin:17 ubuntu:22.04"   # ID:VERSION_ID prefix from /etc/os-release, or "any"
INSTALLED="$HOME/.local/share/my-theme/installed"  # a file or folder that exists only while installed

# Optional: a login screen part (runs with sudo). setup.sh asks before installing it.
LOGIN="login/install.sh"
LOGIN_UNINSTALL="login/uninstall.sh"
LOGIN_INSTALLED="/usr/share/gnome-shell/theme/MyTheme/gnome-shell-theme.gresource"
```

**install.sh** - installs the theme for the current user (runs without sudo).
Exit with a non-zero code if it fails.

**uninstall.sh** - puts the previous look back. `setup.sh --undo` runs it.

Then test it with `bash setup.sh --theme`.
