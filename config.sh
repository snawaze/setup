# setup.sh settings. Edit this file, then run: bash setup.sh

# ================= APPS =================
# To add an app, add one line:
#   "Name | package | flatpak id (or -) | apt"
#   "Name | package | flatpak id | deb  | link to the .deb file"
#   "Name | package | flatpak id | repo | key link | repository line"
# CODENAME is replaced with focal / jammy / noble automatically.
# If an older Ubuntu needs its own fixed .deb, add at the end of a repo line:  | focal=link
# That version is then held, so system updates do not replace it with one that does not run.
# setup.sh also checks every installed app: if its programs need a newer GLIBC than
# the OS has, it replaces the app with the fixed .deb (or tells you to add one).
APPS=(
  "Google Chrome   | google-chrome-stable | com.google.Chrome        | deb  | https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
  "VS Code         | code                 | com.visualstudio.code    | deb  | https://update.code.visualstudio.com/latest/linux-deb-x64/stable"
  "Termius         | termius-app          | com.termius.Termius      | deb  | https://autoupdate.termius.com/linux/Termius.deb"
  "AnyDesk         | anydesk              | com.anydesk.Anydesk      | repo | https://keys.anydesk.com/repos/DEB-GPG-KEY | https://deb.anydesk.com all main"
  "Cloudflare WARP | cloudflare-warp      | -                        | repo | https://pkg.cloudflareclient.com/pubkey.gpg | https://pkg.cloudflareclient.com CODENAME main | focal=https://downloads.cloudflareclient.com/v1/download/focal-intel/version/2026.3.846.0"
  "ChatGPT Desktop | chatgpt              | -                        | repo | CHATGPT_KEY | https://persistent.oaistatic.com/codex-app-prod/linux/deb stable main"
  "Claude Desktop  | claude-desktop       | -                        | repo | https://downloads.claude.ai/claude-desktop/key.asc | https://downloads.claude.ai/claude-desktop/apt/stable stable main"
  "GitHub Desktop  | github-desktop       | io.github.shiftey.Desktop | repo | https://mirror.mwt.me/shiftkey-desktop/gpgkey | https://mirror.mwt.me/shiftkey-desktop/deb any main | focal=https://github.com/shiftkey/desktop/releases/download/release-3.4.1-linux1/GitHubDesktop-linux-amd64-3.4.1-linux1.deb"
  "Flameshot       | flameshot            | org.flameshot.Flameshot  | apt"
  "Avro Bangla     | ibus-avro            | -                        | apt"
)

# ============= OPTIMIZATION =============
# Set to "no" for anything you do not want
DO_COOLING=yes      # CPU 20W/28W limit (only 15W Intel laptop CPUs)
DO_EFFECTS=yes      # Turn off Zorin's Magic Lamp and Window Move effects
DO_SOFTWARE=yes     # Stop the Software app from starting at login
DO_GRADLE=yes       # Android builds: 3 GB RAM, 4 workers, low priority
DO_XORG=yes         # Use Xorg at the next login (Zorin only)
DO_ZRAM=yes         # Compressed swap in RAM (half of RAM, max 8 GB)
DO_CHROME=yes       # Chrome Memory Saver = Maximum, no running in background after close
DO_TERMINAL=yes     # Terminal: dark colors, small info line, clean prompt (no background process)
MOUSE_SPEED="1"      # e.g. "0.5" (-1 to 1). Empty = do not change

# ============= CINEMA SOUND =============
# Dolby-style sound for the whole PC (bash setup.sh --sound). 0 = off, 5 = tuned default, 10 = maximum.
# After changing a number, run  bash setup.sh --sound  again to apply it.
SOUND_BASS=5        # deep bass and punch
SOUND_ECHO=5        # room echo (reverb)
SOUND_SURROUND=5    # wider stereo, "surround" feeling

# ============= AI HELP =============
# When a step fails, an AI (OpenRouter, free models only) reads the log, explains the cause,
# finds a working download link if one is broken, and offers fix commands (run only if you say yes).
# Key: openrouter.key in this folder (git ignores *.key, never share it), ~/.config/pc-setup/openrouter.key
# or set OPENROUTER_API_KEY. No key = setup.sh works as before, without AI.
AI_HELP=yes
AI_TRIES=2          # fix rounds per failed step
# Free models, best first. The first one that is online and not busy is used.
AI_MODELS="z-ai/glm-5.3:free nvidia/nemotron-3.5-super-vl:free prime-intellect/intellect-4:free google/gemma-4-31b-it:free openrouter/free"
