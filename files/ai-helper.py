#!/usr/bin/env python3
"""AI error helper for setup.sh (OpenRouter, free models only).

    python3 ai-helper.py fix    CONTEXT_FILE RESULT_FILE   -> JSON {diagnosis, steps, commands, fixable}
    python3 ai-helper.py report CONTEXT_FILE RESULT_FILE   -> JSON {summary, steps}
    python3 ai-helper.py test   -                RESULT_FILE   -> JSON {model}

The key comes from $OPENROUTER_API_KEY or the file in $AI_KEY_FILE.
The model list comes from $AI_MODELS (first free one that is online wins).
Before calling the model, the AI may ask for read-only facts (package versions,
file lists...). Only whitelisted commands without shell tricks are run for that,
with a time limit and without sudo. Fix commands are NEVER run here: setup.sh
shows them and asks first.
"""
import json
import os
import re
import shlex
import subprocess
import sys
import time
import urllib.error
import urllib.request

API = "https://openrouter.ai/api/v1"
DEFAULT_MODELS = "z-ai/glm-5.3:free nvidia/nemotron-3.5-super-vl:free prime-intellect/intellect-4:free google/gemma-4-31b-it:free openrouter/free"
MAX_LOG = 24000   # characters of log sent to the model
INFO_ROUNDS = 2

# Read-only programs the AI may run to look around
SAFE = {
    "apt-cache", "apt-config", "dpkg", "dpkg-query", "dpkg-deb", "lsb_release", "uname", "getconf", "ldd",
    "ls", "cat", "head", "tail", "grep", "stat", "file", "df", "free", "id", "groups", "which", "whereis",
    "systemctl", "journalctl", "pactl", "flatpak", "snap", "gsettings", "gnome-extensions", "lscpu",
    "lspci", "nproc", "env", "printenv", "readlink", "find", "wc", "sha256sum", "apt-mark", "apt",
}
# sub-commands that would change something
UNSAFE_ARGS = re.compile(r"(^|\s)(--install|--remove|--purge|--configure|install|remove|purge|"
                         r"start|stop|restart|enable|disable|mask|reset|set|hold|unhold|update|upgrade|"
                         r"--delete|-delete|-exec|-execdir|-ok|-fprint|--vacuum\S*|uninstall|repair|"
                         r"remote-add|remote-delete|load-module|unload-module|set-\S+)(\s|$)")
SHELL_TRICKS = re.compile(r"[;&|<>`$\\\n]|\.\.")
# fix commands that are never offered to the user
DANGER = re.compile(r"(rm\s+-[a-z]*[rf][a-z]*\s+(/|/\*|~|/(etc|usr|bin|lib|boot|var|home)\b)(\s|$))|mkfs|\bdd\b.*of=/dev|"
                    r"\b(reboot|shutdown|poweroff|halt|init\s+[06])\b|:\(\)\s*\{|chmod\s+-R\s+777\s+/|"
                    r"(curl|wget)[^|]*\|\s*(sudo\s+)?(ba|z|da)?sh|/etc/(sudoers|passwd|shadow)|\bpasswd\b|"
                    r"\buserdel\b|>\s*/dev/(sd|nvme)|apt(-get)?\s+.*(remove|purge)\s+.*\b(ubuntu-desktop|zorin-os-desktop|sudo|systemd|apt|dpkg|libc6)\b")
SECRET = [
    (re.compile(r"sk-or-v1-[0-9a-f]{20,}"), "<key>"),
    (re.compile(r"(?i)(password|passwd|pwd|secret|token|api[_-]?key)(\s*[=:]\s*)\S+"), r"\1\2<hidden>"),
    (re.compile(r"(?i)(identified\s+(with\s+\S+\s+)?by\s+)'[^']*'"), r"\1'<hidden>'"),
    (re.compile(r"(?i)(authorization:\s*bearer\s+)\S+"), r"\1<hidden>"),
]

SYSTEM = """You are a senior Ubuntu / Zorin OS Linux engineer helping a bash script called setup.sh
that sets up a new PC (apps via apt / .deb / apt repositories / flatpak, system tweaks, web server
OpenLiteSpeed or Apache + PHP + MySQL + phpMyAdmin, PulseEffects/EasyEffects sound, desktop themes).
A step failed. Find the real cause from the log and the facts, then give the smallest safe fix.

Rules for fix commands:
- plain bash, one command per item, non-interactive (add -y / DEBIAN_FRONTEND=noninteractive), may use sudo
- must fit THIS OS version (see the facts); never install packages made for another Ubuntu release
- never: reboot/shutdown, rm -rf on system folders, mkfs, dd, editing /etc/passwd or sudoers,
  disabling security, piping downloads into a shell, removing unrelated packages, changing passwords
- if the fix is only "this app does not support this OS" or needs the user (e.g. a login, a reboot,
  a choice), say so in steps and give no commands
- setup.sh will run the failed step again after your commands, so do not repeat the step itself
  unless that IS the fix
- if a download link is broken or gives the wrong file (404, 403, HTML page, wrong package, too new
  for this OS), find the correct direct HTTPS download link for this OS and put it in "url".
  Check candidate links first with check_url (shape 1). Prefer the vendor's official stable link.
  Do NOT give commands that edit config.sh or download that file: setup.sh retries with "url" and saves it.

Reply with ONE JSON object and nothing else. Two possible shapes:
1) You need facts first (only read-only commands, no sudo, no pipes, no redirection, at most 6;
   check_url does an HTTPS HEAD request and tells you status, final link, file type and size):
   {"need_info": ["apt-cache policy foo", "ls -l /etc/apt/sources.list.d"],
    "check_url": ["https://example.com/app_amd64.deb"]}
2) Final answer:
   {"diagnosis": "one or two sentences: what went wrong and why",
    "steps": ["short plain-English steps the user should know"],
    "commands": ["sudo apt-get -y install ..."],
    "url": "https://... (only when a download link must change, else empty)",
    "fixable": true}"""

REPORT = """You are a senior Ubuntu / Zorin OS Linux engineer. Below is the log of a setup.sh run
(PC setup: apps, tweaks, web server, sound, themes) where some steps still failed after automatic fixes.
Write a short final report for the user. Reply with ONE JSON object and nothing else:
{"summary": "2-3 sentences: what is done and what is still broken and why",
 "steps": ["exact next things to do, with commands where useful, most important first"]}"""


def redact(text):
    for rx, rep in SECRET:
        text = rx.sub(rep, text)
    return text


def key():
    k = os.environ.get("OPENROUTER_API_KEY", "").strip()
    if not k:
        f = os.path.expanduser(os.environ.get("AI_KEY_FILE", "~/.config/pc-setup/openrouter.key"))
        try:
            with open(f) as fh:
                k = fh.read().strip()
        except OSError:
            pass
    if not k:
        raise SystemExit("no OpenRouter key")
    return k


def http(path, body=None, auth=None, timeout=20):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None)
    req.add_header("Content-Type", "application/json")
    req.add_header("X-Title", "pc-setup")
    if auth:
        req.add_header("Authorization", "Bearer " + auth)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def free_models():
    """Wanted models that are free and online now, best first."""
    wanted = (os.environ.get("AI_MODELS") or DEFAULT_MODELS).split()
    try:
        online = {}
        for m in http("/models")["data"]:
            p = m.get("pricing", {})
            arch = m.get("architecture", {})
            if float(p.get("prompt", 1) or 0) == 0 and float(p.get("completion", 1) or 0) == 0 \
                    and "text" in arch.get("output_modalities", ["text"]) and "lyria" not in m["id"]:
                online[m["id"]] = m
    except Exception:
        return [m for m in wanted if m.endswith(":free") or m == "openrouter/free"]
    pick = [m for m in wanted if m in online]
    # nothing from the list is online any more: take the biggest free text models
    if not pick:
        pick = sorted((i for i in online if i != "openrouter/free"),
                      key=lambda i: -online[i].get("context_length", 0))[:3] + ["openrouter/free"]
    return pick


def ask_model(k, models, messages):
    last = "no model answered"
    # free models are often busy (HTTP 429): go through the list up to 3 times, waiting in between
    for m in models + ["(wait 8)"] + models + ["(wait 20)"] + models:
        if m.startswith("(wait"):
            time.sleep(int(m[6:-1]))
            continue
        try:
            r = http("/chat/completions", {"model": m, "messages": messages, "temperature": 0.2,
                                           "max_tokens": 3000, "response_format": {"type": "json_object"}}, auth=k, timeout=150)
            text = (r.get("choices") or [{}])[0].get("message", {}).get("content") or ""
            obj = parse_json(text)
            if obj is not None:
                return m, obj
            last = f"{m}: answer was not JSON: {' '.join(text.split())[:200]!r}"
        except urllib.error.HTTPError as e:
            last = f"{m}: HTTP {e.code} {e.read()[:200].decode(errors='replace')}"
            if e.code in (401, 402):
                raise SystemExit(last)          # bad key or no credit: other models will fail too
        except Exception as e:                  # rate limit, timeout, network: try the next model
            last = f"{m}: {e}"
        print("AI: " + last, file=sys.stderr)
    raise SystemExit(last)


def parse_json(text):
    text = re.sub(r"<think>.*?</think>", "", text, flags=re.S)
    text = re.sub(r"```(?:json)?", "", text)
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        return None
    try:
        return json.loads(m.group(0))
    except ValueError:
        return None


def safe_run(cmd):
    """Run one read-only fact-finding command, or explain why not."""
    if SHELL_TRICKS.search(cmd):
        return "(not run: pipes, redirection and variables are not allowed)"
    try:
        argv = shlex.split(cmd)
    except ValueError:
        return "(not run: could not read the command)"
    prog = os.path.basename(argv[0]) if argv else ""
    if not argv or prog not in SAFE or UNSAFE_ARGS.search(" " + " ".join(argv[1:]) + " ") or \
            (prog in ("dpkg", "apt-mark") and any(re.match(r"^-[a-zA-Z]*[iurPa]", a) and a not in ("-l", "-L", "-s", "-S", "-p") for a in argv[1:])):
        return "(not run: only read-only commands are allowed)"
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=20, stdin=subprocess.DEVNULL)
        out = (p.stdout + p.stderr)[-3000:]
        return f"(exit {p.returncode})\n{out}"
    except Exception as e:
        return f"(failed: {e})"


def check_url(u):
    """HEAD request (follows redirects): is this a real file?"""
    if not re.match(r"^https://[^\s]+$", u):
        return "(not checked: only https links)"
    try:
        req = urllib.request.Request(u, method="HEAD", headers={"User-Agent": "pc-setup"})
        with urllib.request.urlopen(req, timeout=20) as r:
            h = r.headers
            return (f"HTTP {r.status}, final link: {r.geturl()}, type: {h.get('Content-Type')}, "
                    f"size: {h.get('Content-Length')}, name: {h.get('Content-Disposition') or '-'}")
    except urllib.error.HTTPError as e:
        return f"HTTP {e.code}"
    except Exception as e:
        return f"failed: {e}"


def main():
    mode, ctx_file, out_file = sys.argv[1:4]
    k = key()
    models = free_models()
    if mode == "test":
        m, _ = ask_model(k, models, [{"role": "user", "content": 'Reply with exactly {"ok": true}'}])
        result = {"model": m}
    else:
        with open(ctx_file, errors="replace") as f:
            ctx = redact(f.read())
        if len(ctx) > MAX_LOG:          # keep the start (what failed) and the end (latest errors)
            ctx = ctx[:4000] + "\n...(cut)...\n" + ctx[-(MAX_LOG - 4000):]
        msgs = [{"role": "system", "content": SYSTEM if mode == "fix" else REPORT},
                {"role": "user", "content": ctx}]
        for rnd in range(INFO_ROUNDS + 1):
            m, obj = ask_model(k, models, msgs)
            need = (obj.get("need_info") or []) if mode == "fix" else []
            urls = (obj.get("check_url") or []) if mode == "fix" else []
            if not (need or urls) or rnd == INFO_ROUNDS:
                break
            facts = "\n\n".join([f"$ {c}\n{redact(safe_run(str(c)))}" for c in need[:6]] +
                                 [f"check_url {u}\n{check_url(str(u))}" for u in urls[:6]])
            print(f"AI ({m}) looked at:\n{facts}\n", file=sys.stderr)
            msgs += [{"role": "assistant", "content": json.dumps(obj)},
                     {"role": "user", "content": "Facts you asked for:\n" + facts +
                      ("\n\nNow give the final answer." if rnd == INFO_ROUNDS - 1 else "")}]
        # models sometimes send a single string instead of a list
        for f in ("steps", "commands"):
            v = obj.get(f)
            obj[f] = [] if not v else [v] if isinstance(v, str) else [str(x) for x in v] if isinstance(v, list) else [str(v)]
        obj.pop("need_info", None)
        obj.pop("check_url", None)
        if mode == "fix":
            cmds = [" ".join(str(c).split()) for c in obj.get("commands") or [] if str(c).strip()]
            obj["blocked"] = [c for c in cmds if DANGER.search(c)]
            obj["commands"] = [c for c in cmds if not DANGER.search(c)]
            u = str(obj.get("url") or "").strip()
            obj["url"] = u if re.match(r"^https://\S+$", u) else ""
        result = {"model": m, **obj}
    with open(out_file, "w") as f:
        json.dump(result, f)


if __name__ == "__main__":
    main()
