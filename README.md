# PC setup

One script to set up a new Ubuntu 20.04 / 22.04 / 24.04 based PC (Zorin 16/17/18 etc.).

```bash
bash setup.sh
```

It runs these steps in order and skips anything that is already done:

1. **Apps** - Chrome, VS Code, Termius, AnyDesk, WARP, ChatGPT, Claude, GitHub Desktop, Flameshot, Avro.
   You get a numbered list (installed ones are marked) and pick with `1,3,5` or `all`.
   Each app shows a progress bar (download and install percent). Apps that are already
   installed are skipped, and apps this OS cannot run are skipped *before* downloading.
   Downloaded files are deleted after install.
   Every installed app is also checked for programs that need a newer GLIBC than the OS has.
   If an app has a fixed version for this Ubuntu in `config.sh` (`| focal=<.deb link>`),
   the broken one is replaced and the fixed one is held so updates do not break it again.
   Example: GitHub Desktop 3.4.2+ needs GLIBC 2.34, so Ubuntu 20.04 gets 3.4.1.
2. **Shortcuts** - Print Screen opens Flameshot, Avro is added to the keyboard (Super + Space).
3. **Optimization** - CPU cooling, zram, Chrome Memory Saver, terminal look, etc.
4. **Web server** - asks: OpenLiteSpeed or Apache (or skip)
   - OLS: asks which LSPHP versions
   - Apache: asks which PHP versions (PHP-FPM)
   - after PHP is installed, asks which version the global `php` command should use
   - then installs MySQL (asks the root password) and phpMyAdmin
5. **Cinema Sound** - asks whether to add Dolby-style sound to the whole PC:
   10-band equalizer (deep sub-bass, less mud, clear voices, airy highs), bass enhancer,
   exciter, wider stereo (surround feel), smooth room echo and a limiter so loud parts never crackle.
   Uses PulseEffects on PulseAudio PCs (Ubuntu 20.04 / 22.04) and EasyEffects on PipeWire (24.04).
   It starts at login; set `SOUND_BASS`, `SOUND_ECHO`, `SOUND_SURROUND` (0-10) in `config.sh`.
   Open PulseEffects / EasyEffects to fine-tune each part or switch it off.
6. **Desktop theme** - asks whether to install one of the themes in `themes/`.

**AI help (optional).** When a step fails, an AI (OpenRouter, free models only) reads that step's log,
looks around with read-only commands, explains the cause, finds a working download link if one
is broken, and shows the next commands. The commands run only if you answer `y`; then the step is
tried again (up to `AI_TRIES` times). A broken link the AI fixed can be saved into `config.sh`.
If something still fails, you get an AI report with next steps at the end.
Put your key in `openrouter.key` in this folder (git ignores it) or set `OPENROUTER_API_KEY`.
Do not share the folder as a zip with the key inside. No key = everything works as before, without AI.

Run only one part:

| Command | Does |
|---|---|
| `bash setup.sh --apps` | apps + shortcuts |
| `bash setup.sh --optimize` | optimization |
| `bash setup.sh --terminal` | terminal look |
| `bash setup.sh --web` | web server, PHP, MySQL, phpMyAdmin |
| `bash setup.sh --php` | choose which PHP the `php` command uses |
| `bash setup.sh --theme` | desktop theme menu |
| `bash setup.sh --sound` | Cinema Sound (install, or apply new levels from `config.sh`) |
| `bash setup.sh --ai` | test the AI key and let the AI look at the last run's errors |
| `bash setup.sh --check` | show status, change nothing |
| `bash setup.sh --undo` | undo settings, sound and theme (apps and web server stay) |

## Files

```
setup.sh        main script
config.sh       app list and on/off switches - edit this
lib/            the script's parts (ui, apps, optimize, webstack, themes, ...)
files/          helper files the script installs (cooling mode, zram, terminal prompt, sound preset)
themes/         desktop themes - see themes/README.md to add a new one
dist/           ready-to-share zip of the CodeNight theme
```

Log of the last runs: `~/.local/state/pc-setup/setup.log`
