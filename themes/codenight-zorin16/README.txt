CodeNight theme - Zorin OS 16 (16.3)
====================================

INSTALL
  1. Extract the zip.
  2. Right click inside the CodeNight-Zorin16 folder > Open in Terminal, then type:
         bash install.sh
     (no sudo, no internet needed)
  3. Log out and log back in.

LOGIN SCREEN (optional, needs the administrator password)
         sudo bash login/install.sh
  Gives the login screen the CodeNight background, colors, font and cursor.
  Back to Zorin's login screen:  sudo bash login/uninstall.sh

GO BACK TO THE OLD LOOK
         bash uninstall.sh
  Theme, fonts, wallpaper and terminal go back to how they were before install.

WHAT YOU GET
  - Dark theme for apps, panel and menus, plus icons, wallpaper and fonts
  - Glossy black mouse cursor
  - Window buttons (close, minimize, maximize) with their signs always visible
  - Terminal: a new color profile named "CodeNight". Your old profile stays:
    Terminal > Preferences > Profiles
  - Terminal prompt: folder, git branch, command time, error code; RAM/load/battery in a new window
  - Terminal shortcuts: ll, .., ... ; type a few letters and press Up/Down to search old commands
  - extra/vscode-settings.txt : paste it into VS Code settings.json, right after the first {

GOOD TO KNOW
  - The installer copies your PC's ZorinBlue-Dark theme and puts the CodeNight colors on it.
    No system files are changed; everything goes into your home folder.
  - A few lines marked "CodeNight terminal" are added to the end of ~/.bashrc and ~/.inputrc.
    If you do not want the prompt, delete those lines from .bashrc.

TROUBLESHOOTING
  - Panel color did not change: log out / log in
  - Panel looks broken: bash uninstall.sh
  - Snap/Flatpak apps may not follow the theme

LICENSE
  Theme and icons are made from the Zorin OS theme/icons; their license applies.
  Inter and JetBrains Mono fonts: SIL Open Font License 1.1.
