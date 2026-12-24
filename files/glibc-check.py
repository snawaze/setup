#!/usr/bin/env python3
"""Find programs that need a newer GLIBC than this OS has.

    dpkg -L <package> | glibc-check.py 2.31

Prints "<needed version> <file>" for every program that needs more than the given
version and exits with 1 if there is any. Only programs (ELF files with an
interpreter) are checked: optional libraries that an app loads only when needed
do not stop it from running. Only the ELF headers and version table are read
(through mmap), so even large files are cheap to check.
"""
import mmap, struct, sys

def ver(s):
    return tuple(int(x) for x in s.split('.') if x.isdigit())

def glibc_needed(d):
    """Highest GLIBC_x.y version a 64-bit ELF program asks for, or None."""
    if d[:4] != b'\x7fELF' or d[4] != 2 or d[5] != 1:          # 64-bit little-endian only
        return None
    phoff, shoff = struct.unpack_from('<QQ', d, 0x20)
    phentsize, phnum, shentsize, shnum = struct.unpack_from('<HHHH', d, 0x36)
    # a program has PT_INTERP (the dynamic loader); plain libraries do not
    if not any(struct.unpack_from('<I', d, phoff + i * phentsize)[0] == 3 for i in range(phnum)):
        return None
    if not shoff or shoff + shnum * shentsize > len(d):
        return None
    secs = [struct.unpack_from('<IIQQQQIIQQ', d, shoff + i * shentsize) for i in range(shnum)]
    best = None
    for s in secs:
        if s[1] != 0x6ffffffe:                                  # SHT_GNU_verneed
            continue
        off, count, strtab = s[4], s[7], secs[s[6]][4]
        for _ in range(count):
            _, cnt, _, aux, nxt = struct.unpack_from('<HHIII', d, off)
            a = off + aux
            for _ in range(cnt):
                _, _, _, name, anext = struct.unpack_from('<IHHII', d, a)
                end = d.find(b'\0', strtab + name)
                n = d[strtab + name:end].decode('ascii', 'replace') if end > 0 else ''
                if n.startswith('GLIBC_') and n[6:7].isdigit():
                    v = ver(n[6:]); best = v if best is None or v > best else best
                if not anext: break
                a += anext
            if not nxt: break
            off += nxt
    return best

limit = ver(sys.argv[1]); found = 0
for line in sys.stdin:
    p = line.rstrip('\n')
    try:
        with open(p, 'rb') as f:
            if f.read(4) != b'\x7fELF': continue
            with mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as m:
                need = glibc_needed(m)
    except (OSError, ValueError, struct.error, IndexError):
        continue
    if need and need > limit:
        print('.'.join(map(str, need)), p); found = 1
sys.exit(found)
