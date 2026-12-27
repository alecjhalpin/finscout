#!/usr/bin/env python3
"""Checks the colour tokens in Theme.swift against WCAG AA (4.5:1 for text). Exits 1 on a failure."""
import pathlib, re, sys
src = pathlib.Path(__file__).resolve().parent.parent.joinpath("FinScout/Design/Theme.swift").read_text()
tok = {n: (int(a, 16), int(b, 16)) for n, a, b in re.findall(r"static let (\w+) = token\(0x(\w{6}), 0x(\w{6})[,)]", src)}
strong = {n: (int(a, 16), int(b, 16)) for n, a, b in re.findall(r"static let (\w+) = token\([^\n]*strong: \(0x(\w{6}), 0x(\w{6})\)", src)}
def lum(v):
    out = 0
    for shift, k in ((16, .2126), (8, .7152), (0, .0722)):
        c = (v >> shift & 255) / 255
        out += k * (c / 12.92 if c <= .03928 else ((c + .055) / 1.055) ** 2.4)
    return out
def ratio(a, b):
    a, b = sorted((lum(a), lum(b)), reverse=True); return (a + .05) / (b + .05)
def mix(a, b, t): return sum(round((a >> s & 255) * t + (b >> s & 255) * (1 - t)) << s for s in (16, 8, 0))
bad = 0
for mode in (0, 1):
    for fg in ("text", "muted", "pine", "teal", "clay", "positive", "attention", "failure"):
        for bg in ("surface", "raised", "sand"):
            f, b = tok[fg][mode], tok[bg][mode]
            for name, back in ((bg, b), (f"{bg} tinted 12%", mix(f, b, .12))):
                if (fg == "clay" or bg == "sand") and name != bg: continue  # clay is never used for badges
                r = ratio(f, back); ok = r >= 4.5; bad += not ok
                if not ok or name == bg: print(f"{'ok  ' if ok else 'FAIL'} {['light', 'dark'][mode]} {fg} on {name}: {r:.2f}")
    for fill in ("pineFill", "clayFill"):
        r = ratio(tok["onFill"][mode], tok[fill][mode]); bad += r < 4.5
        print(f"{'ok  ' if r >= 4.5 else 'FAIL'} {['light', 'dark'][mode]} onFill on {fill}: {r:.2f}")
    for fg, bg in (("text", "sage"), ("positive", "sage"), ("text", "peach"), ("attention", "peach"), ("clay", "peach")):
        r = ratio(tok[fg][mode], tok[bg][mode]); bad += r < 4.5
        print(f"{'ok  ' if r >= 4.5 else 'FAIL'} {['light', 'dark'][mode]} {fg} on {bg}: {r:.2f}")
for mode in (0, 1):  # Increase Contrast aims for 7:1
    r = min(ratio(strong["muted"][mode], tok[bg][mode]) for bg in ("surface", "raised", "sand")); bad += r < 7
    print(f"{'ok  ' if r >= 7 else 'FAIL'} {['light', 'dark'][mode]} muted with Increase Contrast: {r:.2f}")
sys.exit(bad > 0)
