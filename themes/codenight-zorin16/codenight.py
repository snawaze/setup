#!/usr/bin/env python3
"""CodeNight for Zorin OS 16. Run install.sh / uninstall.sh instead of this file."""
import colorsys, json, os, re, shutil, subprocess, sys, tarfile, time
import gi
from gi.repository import Gio, GLib

HERE = os.path.dirname(os.path.abspath(__file__)); FILES = os.path.join(HERE, 'files'); HOME = os.path.expanduser('~')
NAME, BASE = 'CodeNight-Dark', '/usr/share/themes/ZorinBlue-Dark'
THEME = HOME+'/.themes/'+NAME; ICONS = HOME+'/.local/share/icons'; FONTS = HOME+'/.local/share/fonts/codenight'
WALL = HOME+'/.local/share/backgrounds/codenight-editor.png'; STATE = HOME+'/.local/share/codenight-zorin16'; BACKUP = STATE+'/backup.json'
USER_THEME = 'user-theme@gnome-shell-extensions.gcampax.github.com'

# ---------- settings (anything this Zorin version does not have is skipped) ----------
def settings(schema, path=None):
    default = Gio.SettingsSchemaSource.get_default(); s = default.lookup(schema, True)
    if s is None and schema.endswith('user-theme'):
        for root in (HOME+'/.local/share', '/usr/share'):
            d = root+'/gnome-shell/extensions/'+USER_THEME+'/schemas'
            if s is None and os.path.exists(d+'/gschemas.compiled'):
                s = Gio.SettingsSchemaSource.new_from_directory(d, default, False).lookup(schema, False)
    return (Gio.Settings.new_full(s, None, path), s) if s else (None, None)

IF, WM, BG, SS = 'org.gnome.desktop.interface', 'org.gnome.desktop.wm.preferences', 'org.gnome.desktop.background', 'org.gnome.desktop.screensaver'
UT, SH, TL = 'org.gnome.shell.extensions.user-theme', 'org.gnome.shell', 'org.gnome.Terminal.Legacy.Settings'
def wanted():
    w = 'file://'+WALL
    return [(IF, 'color-scheme', 'prefer-dark'), (IF, 'gtk-theme', NAME), (IF, 'icon-theme', NAME), (IF, 'cursor-theme', 'CodeNight-Cursors'),
            (IF, 'font-name', 'Inter 10'), (IF, 'document-font-name', 'Inter 11'), (IF, 'monospace-font-name', 'JetBrains Mono 11'),
            (WM, 'titlebar-font', 'Inter Semi-Bold 10'), (WM, 'button-layout', 'close,minimize,maximize:appmenu'),
            (BG, 'picture-uri', w), (BG, 'picture-uri-dark', w), (BG, 'picture-options', 'zoom'), (SS, 'picture-uri', w), (UT, 'name', NAME),
            (TL, 'theme-variant', 'dark'), (TL, 'default-show-menubar', False)]

def backup():
    if os.path.exists(BACKUP): return            # keep the first, original one
    old = []
    for schema, key in [(a, b) for a, b, _ in wanted()]+[(SH, 'enabled-extensions')]:
        s, sc = settings(schema)
        if s and sc.has_key(key):
            v = s.get_user_value(key); old.append([schema, key, v.print_(True) if v is not None else None])
    s, sc = settings('org.gnome.Terminal.ProfilesList', TERM+'profiles:/'); term = {}
    if s: term = {'list': list(s.get_strv('list')), 'default': s.get_string('default'), 'list_set': s.get_user_value('list') is not None, 'default_set': s.get_user_value('default') is not None}
    with open(BACKUP, 'w') as f: json.dump({'keys': old, 'terminal': term}, f, indent=1)

def put(schema, key, value):
    s, sc = settings(schema)
    if not s or not sc.has_key(key): print('  - not in this version, skipped:', schema.split('.')[-1], key); return False
    return s.set_boolean(key, value) if isinstance(value, bool) else s.set_string(key, value)

# ---------- recolouring ----------
C = json.load(open(FILES+'/colors.json'))
RX = re.compile(r'#[0-9a-fA-F]{6}\b|(rgba?\(\s*)(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?=\s*[,)])')
tup = lambda h: tuple(int(h[i:i+2], 16) for i in (1, 3, 5))
lum = lambda c: (.3*c[0]+.59*c[1]+.11*c[2])/255
def curve(table):          # dark-to-light ramp of the theme's blue-greys
    pts = {}
    for a, b in table.items():
        h, l, s = colorsys.rgb_to_hls(*[v/255 for v in tup(a)])
        if s < .3 and .5 <= h <= .65: pts[round(lum(tup(a)), 3)] = tup(b)
    return sorted(pts.items())
CURVES = {k: curve(v) for k, v in C.items()}

def convert(hexa, kind):
    if hexa in C[kind]: return C[kind][hexa]
    other = C['text' if kind == 'other' else 'other']
    c = tup(hexa); h, l, s = colorsys.rgb_to_hls(*[v/255 for v in c])
    if s < .3 and hexa in other: return other[hexa]
    if max(c)-min(c) < 6:                                   # plain grey: only dark surfaces change
        if not .04 < l < .3: return hexa
    elif not .47 <= h <= .67: return hexa                   # red, green, orange... stay
    elif s >= .3:                                           # Zorin's blue
        if l > .7 and kind == 'text': return '#c8d0e0' if l < .92 else '#f0f3fa'
        if l > .7: k = min(1, max(0, (l-.86)/.14)); base = (122, 162, 247); return '#%02x%02x%02x' % tuple(round(v+(255-v)*k) for v in base)
        if l > .35: k = min(1.0, .72+l*.6); return '#%02x%02x%02x' % tuple(round(v*k) for v in (122, 162, 247))
    p = CURVES['other']; x = lum(c)                          # blue-grey: follow the ramp
    if x <= p[0][0]: f = x/p[0][0]; return '#%02x%02x%02x' % tuple(round(v*f) for v in p[0][1])
    for (x0, a), (x1, b) in zip(p, p[1:]):
        if x <= x1: f = (x-x0)/(x1-x0); return '#%02x%02x%02x' % tuple(round(u+(v-u)*f) for u, v in zip(a, b))
    return '#%02x%02x%02x' % p[-1][1] if kind == 'other' else '#c8d0e0'

def is_text(t, i):
    d = t[max(t.rfind(ch, 0, i) for ch in '{;}\n')+1:i]
    m = re.match(r'\s*@define-color\s+(\S+)', d)
    if m: return bool(re.search('fg|text', m.group(1))) and not re.search('select|accent|link', m.group(1))
    return bool(re.match(r'\s*(color|caret-color)\s*:', d))

def recolor(t):
    def f(m):
        kind = 'text' if is_text(t, m.start()) else 'other'
        if m.group(0)[0] == '#': return convert(m.group(0).lower(), kind)
        n = tup(convert('#%02x%02x%02x' % tuple(int(m.group(i)) for i in (2, 3, 4)), kind))
        return m.group(1)+', '.join(map(str, n))
    return RX.sub(f, t)

SIGNS = {'close': ('#f7768e', '#ff9fb1', 'M4.7 4.7 9.3 9.3M9.3 4.7 4.7 9.3', 1.7), 'minimize': ('#e0af68', '#f7cd8d', 'M4.5 7H9.5', 2), 'maximize': ('#9ece6a', '#bdea8c', 'M4.5 4.5H9.5V9.5H4.5Z', 1.3)}
def titlebar(d):                                            # coloured buttons whose signs are always visible
    os.makedirs(d+'/assets', exist_ok=True); bars = 'headerbar, .titlebar:not(headerbar), headerbar:backdrop, .titlebar:not(headerbar):backdrop'
    r = ['', '/* >>> CodeNight title bar */', bars+' { background-color: #0b0d12; background-image: none; }']
    base = 'background-color: transparent; background-size: 14px 14px; background-repeat: no-repeat; background-position: center; border: none; box-shadow: none; animation: none; transition: none;'
    for n, (c, hover, p, w) in SIGNS.items():
        for s, fill in (('', c), ('-hover', hover)):
            with open(d+'/assets/tl-%s%s.svg' % (n, s), 'w') as f:
                f.write('<svg xmlns="http://www.w3.org/2000/svg" width="14" height="14"><circle cx="7" cy="7" r="6.5" fill="%s"/><path d="%s" stroke="#0b0d12" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>' % (fill, p, w))
        q = [x+'button.titlebutton.'+n+':not(.appmenu)' for x in ('', 'headerbar.titlebar ', 'headerbar.default-decoration ', '.titlebar ')]
        j = lambda s: ', '.join(x+s for x in q)
        r += ['%s, %s { %s background-image: url("assets/tl-%s.svg"); min-width: 16px; min-height: 16px; padding: 3px; margin: 0 1px; }' % (j(''), j(':backdrop'), base, n),
              '%s, %s { %s background-image: url("assets/tl-%s-hover.svg"); }' % (j(':hover'), j(':active'), base, n),
              '%s { opacity: 0; color: transparent; -gtk-icon-shadow: none; -gtk-icon-transform: scale(0.01); }' % j(' image'), '%s { opacity: .75; }' % j(':backdrop')]
    for f in ('gtk.css', 'gtk-dark.css'):
        if f == 'gtk.css' or os.path.exists(d+'/'+f):
            with open(d+'/'+f, 'a') as o: o.write('\n'.join(r)+'\n')

def usable(p):                                              # a real stylesheet, not a stub that points to a binary file
    return os.path.exists(p) and len(RX.findall(open(p, encoding='utf-8').read())) > 100

def build_theme():
    tmp = STATE+'/theme'; shutil.rmtree(tmp, ignore_errors=True); os.makedirs(tmp); shell = False
    for part in ('gtk-2.0', 'gtk-3.0', 'gnome-shell', 'metacity-1', 'xfwm4'):
        src = BASE+'/'+part
        if part == 'gtk-3.0' and not usable(src+'/gtk.css'):
            print('  - Zorin GTK3 file not found, using the bundled copy'); src = FILES+'/gtk-3.0'
        if part == 'gnome-shell':
            shell = usable(src+'/gnome-shell.css')
            if not shell: print('  - panel theme file not found, the panel keeps its look'); continue
        if os.path.isdir(src): shutil.copytree(src, tmp+'/'+part, ignore=shutil.ignore_patterns('*.gresource'))
    for root, _, names in os.walk(tmp):
        for n in names:
            p = os.path.join(root, n)
            if n.endswith(('.css', '.svg', '.xml')) or n == 'gtkrc':
                with open(p, encoding='utf-8') as f: t = f.read()
                os.chmod(p, 0o644)
                with open(p, 'w', encoding='utf-8') as f: f.write(recolor(t))
    titlebar(tmp+'/gtk-3.0')
    if shell:                                               # lock screen in the same style as the login screen
        shutil.copy(FILES+'/login-background.png', tmp+'/gnome-shell/assets/login-background.png')
        with open(tmp+'/gnome-shell/gnome-shell.css', 'a') as o: o.write(open(FILES+'/login.css').read())
    with open(tmp+'/index.theme', 'w') as f:
        f.write('[Desktop Entry]\nType=X-GNOME-Metatheme\nName=%s\nComment=CodeNight for Zorin OS 16\nEncoding=UTF-8\n\n[X-GNOME-Metatheme]\nGtkTheme=%s\nMetacityTheme=%s\nIconTheme=%s\nCursorTheme=CodeNight-Cursors\nButtonLayout=close,minimize,maximize:appmenu\n' % ((NAME,)*4))
    shutil.rmtree(THEME, ignore_errors=True); os.makedirs(os.path.dirname(THEME), exist_ok=True); shutil.move(tmp, THEME)
    return shell

# ---------- terminal: an extra colour profile, the prompt, and tab-completion keys ----------
TERM = '/org/gnome/terminal/legacy/'; TID = 'c0de0016-c0de-4c0d-8c0d-c0de00000016'; PROMPT = HOME+'/.config/codenight/prompt.sh'
A, Z = '# >>> CodeNight terminal >>>', '# <<< CodeNight terminal <<<'
def read(p): return open(p, encoding='utf-8').read() if os.path.exists(p) else ''
def write(p, t):
    with open(p, 'w', encoding='utf-8') as f: f.write(t)
def without(t): return re.sub(r'\n?'+re.escape(A)+'.*?'+re.escape(Z)+r'\n?', '', t, flags=re.S)

def terminal_on():
    lst, _ = settings('org.gnome.Terminal.ProfilesList', TERM+'profiles:/')
    prof, sc = settings('org.gnome.Terminal.Legacy.Profile', TERM+'profiles:/:'+TID+'/')
    if lst and prof:
        for k, v in json.load(open(FILES+'/terminal.json')).items():
            if sc.has_key(k): prof.set_value(k, GLib.Variant.parse(sc.get_key(k).get_value_type(), v, None, None))
        ids = list(lst.get_strv('list'))
        if TID not in ids: lst.set_strv('list', ids+[TID])
        lst.set_string('default', TID)
    else: print('  - GNOME Terminal not found, color profile skipped')
    os.makedirs(os.path.dirname(PROMPT), exist_ok=True); shutil.copy(FILES+'/prompt.sh', PROMPT)
    rc = HOME+'/.bashrc'
    write(rc, without(read(rc))+'\n'+A+'\n[ -r ~/.config/codenight/prompt.sh ] && . ~/.config/codenight/prompt.sh\n'+Z+'\n')
    rc = HOME+'/.inputrc'; old = without(read(rc))
    write(rc, old+'\n'+A+'\n'+('' if old.strip() else '$include /etc/inputrc\n')+read(FILES+'/inputrc')+Z+'\n')

def terminal_off(old):
    lst, _ = settings('org.gnome.Terminal.ProfilesList', TERM+'profiles:/')
    prof, sc = settings('org.gnome.Terminal.Legacy.Profile', TERM+'profiles:/:'+TID+'/')
    if lst and prof:
        ids = [i for i in lst.get_strv('list') if i != TID]
        if lst.get_string('default') == TID:
            if old.get('default') in ids: lst.set_string('default', old['default'])
            elif ids: lst.set_string('default', ids[0])
        if ids == old.get('list') and not old.get('list_set'): lst.reset('list')
        else: lst.set_strv('list', ids)
        if not old.get('default_set') and lst.get_string('default') == old.get('default'): lst.reset('default')
        for k in sc.list_keys(): prof.reset(k)
    for rc in (HOME+'/.bashrc', HOME+'/.inputrc'):
        t = read(rc)
        if A not in t: continue
        t = without(t)
        if t.strip(): write(rc, t)
        else: os.remove(rc)
    shutil.rmtree(os.path.dirname(PROMPT), ignore_errors=True)

def install(force):
    info = open('/etc/os-release').read(); v = re.search(r'^VERSION_ID="?([\d.]+)', info, re.M)
    if not force and not ('zorin' in info.lower() and v and v.group(1).split('.')[0] == '16'):
        sys.exit('This theme is only for Zorin OS 16. Nothing was changed.')
    if os.path.isdir(THEME) and not os.path.exists(BACKUP): sys.exit(THEME+' already exists (another version). Nothing was changed.')
    os.makedirs(STATE, exist_ok=True); backup()
    print('1/5 Building theme...'); shell = build_theme()
    print('2/5 Icons, cursor, wallpaper...')
    os.makedirs(ICONS, exist_ok=True)
    for d in (NAME, 'CodeNight-Cursors'): shutil.rmtree(ICONS+'/'+d, ignore_errors=True)
    with tarfile.open(FILES+'/icons.tar.xz') as t: t.extractall(ICONS)
    link = HOME+'/.icons/CodeNight-Cursors'; os.makedirs(HOME+'/.icons', exist_ok=True)
    if os.path.islink(link): os.remove(link)
    if not os.path.exists(link): os.symlink(ICONS+'/CodeNight-Cursors', link)
    os.makedirs(os.path.dirname(WALL), exist_ok=True); shutil.copy(FILES+'/codenight-editor.png', WALL)
    print('3/5 Fonts...')
    have = subprocess.run(['fc-list', ':', 'family'], stdout=subprocess.PIPE, universal_newlines=True).stdout
    for fam, pre in (('Inter', 'Inter-'), ('JetBrains Mono', 'JetBrainsMono-')):
        if not re.search(r'(^|,)%s(,|$)' % fam, have, re.M):
            os.makedirs(FONTS, exist_ok=True)
            for f in os.listdir(FILES+'/fonts'):
                if f.startswith(pre): shutil.copy(FILES+'/fonts/'+f, FONTS)
    if os.path.isdir(FONTS): subprocess.run(['fc-cache', '-f', FONTS])
    print('4/5 Terminal...'); terminal_on()
    print('5/5 Applying...')
    put(IF, 'gtk-theme', 'Adwaita-dark'); Gio.Settings.sync(); time.sleep(1)      # makes open windows reload
    for schema, key, value in wanted():
        if schema == UT:
            if not shell: continue
            subprocess.run(['gnome-extensions', 'enable', USER_THEME], stderr=subprocess.DEVNULL)
            put(UT, 'name', ''); Gio.Settings.sync(); time.sleep(.5)
        put(schema, key, value)
    Gio.Settings.sync(); print('\nDone! Log out and log back in once.\nTo go back to the old look: bash uninstall.sh')

def uninstall():
    if not os.path.exists(BACKUP): sys.exit('Backup not found, so nothing was changed.')
    saved = json.load(open(BACKUP)); terminal_off(saved['terminal'])
    for schema, key, v in saved['keys']:
        s, sc = settings(schema)
        if not s or not sc.has_key(key): continue
        if v is None: s.reset(key)
        elif key == 'enabled-extensions':
            if USER_THEME not in v: subprocess.run(['gnome-extensions', 'disable', USER_THEME], stderr=subprocess.DEVNULL)
        else: s.set_value(key, GLib.Variant.parse(None, v, None, None))
    Gio.Settings.sync()
    for d in (THEME, ICONS+'/'+NAME, ICONS+'/CodeNight-Cursors', FONTS, STATE): shutil.rmtree(d, ignore_errors=True)
    for f in (HOME+'/.icons/CodeNight-Cursors', WALL):
        if os.path.lexists(f): os.remove(f)
    print('The old look is back.')

if __name__ == '__main__':
    if os.geteuid() == 0: sys.exit('Run without sudo.')
    if sys.argv[1:2] == ['uninstall']: uninstall()
    else: install('--force' in sys.argv)
