# AI help when a step fails (OpenRouter, free models). Sourced by setup.sh.
#
# Without a key (or with AI_HELP=no) nothing here runs and setup.sh works exactly as before.
# When a step fails: the AI reads that step's log and the OS facts, may look around with
# read-only commands, then explains the cause and gives fix commands and/or a working
# download link. Fix commands run only after you say yes; then the step is tried again.

# Key: $OPENROUTER_API_KEY, or openrouter.key in this folder (git ignores it), or ~/.config/pc-setup/openrouter.key
if [ -z "$AI_KEY_FILE" ]; then
  AI_KEY_FILE=$ROOT/openrouter.key
  [ -s "$AI_KEY_FILE" ] || AI_KEY_FILE=$HOME/.config/pc-setup/openrouter.key
fi
AI_URL=""     # a download link the AI found, used by the next try of the step

ai_on() {
  [ "${AI_HELP:-yes}" = yes ] && command -v python3 >/dev/null || return 1
  [ -n "$OPENROUTER_API_KEY" ] || [ -s "$AI_KEY_FILE" ]
}
log_lines() { [ -e "$LOG" ] && wc -l < "$LOG" || echo 0; }
ai_py() { AI_KEY_FILE=$AI_KEY_FILE AI_MODELS=$AI_MODELS python3 -I "$ROOT/files/ai-helper.py" "$@"; }

# What the AI needs to know about this PC
ai_facts() {
  echo "PC facts:"
  echo "- OS: $PRETTY_NAME (Ubuntu $UVER base, codename $CODENAME), $(dpkg --print-architecture 2>/dev/null)"
  echo "- kernel $(uname -r), GLIBC $GLIBC, desktop ${XDG_CURRENT_DESKTOP:-?} (${XDG_SESSION_TYPE:-?})"
  echo "- sound server: $(pactl info 2>/dev/null | sed -n 's/^Server Name: //p')"
  echo "- free disk on /: $(df -h / 2>/dev/null | awk 'NR==2{print $4}'), RAM: $(free -h 2>/dev/null | awk '/^Mem/{print $2}')"
  echo "- command run: bash setup.sh ${SETUP_ARGS:-(everything)}"
  echo
}

# Show the AI answer; fills AI_CMDS and AI_URL. 1 = nothing to try.
ai_show() {
  local out
  out=$(python3 -I - "$1" <<'EOF'
import json, sys
r = json.load(open(sys.argv[1]))
print("M", r.get("model", "?"))
print("D", " ".join(str(r.get("diagnosis") or "No diagnosis.").split()))
for s in r.get("steps") or []: print("S", " ".join(str(s).split()))
for c in r.get("commands") or []: print("C", c)
for c in r.get("blocked") or []: print("B", c)
if r.get("url"): print("U", r["url"])
EOF
) || return 1
  AI_CMDS=(); AI_URL=""
  local t v
  while IFS= read -r t; do
    v=${t:2}
    case ${t:0:1} in
      M) echo "  ${CC}🤖 AI${C0} ${CD}($v)${C0}" ;;
      D) echo "    ${CB}Cause:${C0} $v" ;;
      S) echo "    • $v" ;;
      C) AI_CMDS+=("$v") ;;
      B) echo "    ${CR}blocked (unsafe):${C0} $v" ;;
      U) AI_URL=$v; echo "    ${CB}Working download link:${C0} $v" ;;
    esac
  done <<<"$out"
  if [ ${#AI_CMDS[@]} -gt 0 ]; then
    echo "    ${CB}Next commands:${C0}"
    for v in "${AI_CMDS[@]}"; do echo "      ${CY}\$ $v${C0}"; done
  fi
  [ ${#AI_CMDS[@]} -gt 0 ] || [ -n "$AI_URL" ]
}

# ai_fix "label" "extra context" LOG_START_LINE [retry command...]
ai_fix() {
  local label=$1 extra=$2 start=$3 round c i rc ctx res; shift 3
  work_dir; ctx=$WORK/ai-ctx; res=$WORK/ai-res
  { ai_facts; echo "Failed step: $label"; [ -n "$extra" ] && printf '%s\n' "$extra"
    echo; echo "Log of this step:"; tail -n +$((start + 1)) "$LOG" | tail -n 300; } > "$ctx"

  for round in $(seq "${AI_TRIES:-2}"); do
    echo
    rm -f "$res"
    if ! spin "AI is checking the error" ai_py fix "$ctx" "$res" || [ ! -s "$res" ]; then
      info "AI could not answer right now (free models may be busy). Details: $LOG"; return 1
    fi
    if ! ai_show "$res"; then info "AI has no automatic fix for this one, see the steps above"; return 1; fi
    [ $# -gt 0 ] || { info "Run these yourself, then run setup.sh again"; return 1; }

    if [ ${#AI_CMDS[@]} -gt 0 ] && ! { ask_tty && ask_yes "Run these commands now?" n; }; then
      ask_tty || info "No keyboard: commands not run"
      [ -n "$AI_URL" ] || { skip "AI fix not run"; return 1; }
      AI_CMDS=()   # still try the new download link
    fi
    if [ ${#AI_CMDS[@]} -gt 0 ]; then
      get_sudo
      echo "Fix attempt $round (commands you approved):" >> "$ctx"
      i=0
      for c in "${AI_CMDS[@]}"; do
        echo "### AI fix: $c" >>"$LOG"
        spin "Fix $((++i))/${#AI_CMDS[@]}" env DEBIAN_FRONTEND=noninteractive timeout 900 bash -c "$c" </dev/null; rc=$?
        [ $rc = 0 ] && ok "$c" || bad "$c (exit $rc)"
        echo "\$ $c   -> exit $rc" >> "$ctx"
      done
    fi
    [ -n "$AI_URL" ] && echo "Download link tried: $AI_URL" >> "$ctx"

    info "Trying again: $label"
    start=$(log_lines); FAILED=0
    "$@"
    if [ $FAILED = 0 ]; then ok "$label ${CG}fixed with AI help${C0}"; AI_URL=""; return 0; fi
    { echo; echo "The step still fails after this. New log:"; tail -n +$((start + 1)) "$LOG" | tail -n 200; } >> "$ctx"
  done
  AI_URL=""
  return 1
}

# try_step "label" "extra context" command...   runs a step; if it fails, the AI helps
try_step() {
  local label=$1 extra=$2 before=$FAILED start; shift 2
  start=$(log_lines); FAILED=0
  "$@"
  [ $FAILED = 1 ] && ai_on && ai_fix "$label" "$extra" "$start" "$@"
  [ "$before" = 1 ] && FAILED=1
  return 0
}

# Final report when something still failed (called by finish)
ai_report() {
  local ctx res
  ai_on || return 0
  work_dir; ctx=$WORK/ai-report; res=$WORK/ai-report.json
  { ai_facts; echo "Log of this run:"; tail -n +$((RUN_START + 1)) "$LOG" | tail -n 400; } > "$ctx"
  spin "AI is writing a final report" ai_py report "$ctx" "$res" && [ -s "$res" ] || return 0
  section "AI report"
  python3 -I - "$res" <<'EOF'
import json, sys, textwrap
r = json.load(open(sys.argv[1]))
print(textwrap.fill(" ".join(str(r.get("summary", "")).split()), 90, initial_indent="  ", subsequent_indent="  "))
for i, s in enumerate(r.get("steps") or [], 1):
    print(textwrap.fill(" ".join(str(s).split()), 90, initial_indent=f"  {i}. ", subsequent_indent="     "))
EOF
}

# bash setup.sh --ai   check the key and look at the errors of the last run
ai_cmd() {
  section "AI helper"
  if ! ai_on; then
    bad "No OpenRouter key. Put it in $AI_KEY_FILE (chmod 600) or set OPENROUTER_API_KEY"; return
  fi
  work_dir
  if spin "Testing the AI connection" ai_py test - "$WORK/ai-test" && [ -s "$WORK/ai-test" ]; then
    ok "AI works ${CD}(model: $(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["model"])' "$WORK/ai-test"))${C0}"
  else bad "AI did not answer (key, network or busy free models)"; log_tail; return; fi
  # the run before this one
  local from
  from=$(grep -n '^=== ' "$LOG" | tail -2 | head -1 | cut -d: -f1)
  if [ -z "$from" ] || ! tail -n +"$from" "$LOG" | grep -q '^ERROR:'; then ok "No errors in the last run"; return; fi
  info "Errors found in the last run, asking the AI"
  ai_fix "Last run of setup.sh" "" $((from - 1))
}
