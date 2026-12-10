#!/usr/bin/env python3
"""Writes docs/requirements-light.svg and docs/requirements-dark.svg for README.md's Requirements.
Edit `rows` and run again: python3 docs/make-requirements.py"""
import os

OUT = os.path.dirname(os.path.abspath(__file__))

# (label, requirement, enforced by setup/require.sh, note under it or "")
rows = [
    ("Mac", "Apple M3 or newer", True,
     "Recommended: M5 Pro or better. M3 is the floor for hardware ray tracing."),
    ("Memory", "24 GB or more", False,
     "Recommended: 32 GB for Series S, 48 GB for Series X."),
    ("macOS", "27 or newer", True, "Tested with 27.2.1."),
    ("CrossOver", "Preview 27.0.0.41303 or newer, D3DMetal 4 or newer", True,
     "Tested with D3DMetal 4.0b3. Newer versions run, with an “untested” notice."),
    ("Title", "Your own Xbox Series files, at the supported build", True, ""),
]

# GitHub's own light and dark colours
themes = {
    "light": dict(bg="#ffffff", border="#d1d9e0", label="#59636e", main="#1f2328",
                  sub="#59636e", line="#d1d9e0", pill_bg="#ddf4ff", pill_fg="#0969da"),
    "dark": dict(bg="#0d1117", border="#3d444d", label="#9198a1", main="#f0f6fc",
                 sub="#9198a1", line="#3d444d", pill_bg="#121d2f", pill_fg="#4493f8"),
}

W, RH, PAD = 880, 72, 24  # width, row height (the same for every row), side padding
H = RH * len(rows) + 8
FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Noto Sans', Helvetica, Arial, sans-serif"
# GitHub's Octicon "lock" (16 px)
LOCK = ("M4 4a4 4 0 0 1 8 0v2h.25c.966 0 1.75.784 1.75 1.75v5.5A1.75 1.75 0 0 1 12.25 15h-8.5"
        "A1.75 1.75 0 0 1 2 13.25v-5.5C2 6.784 2.784 6 3.75 6H4Zm8.25 3.5h-8.5a.25.25 0 0 0-.25.25v5.5"
        "c0 .138.112.25.25.25h8.5a.25.25 0 0 0 .25-.25v-5.5a.25.25 0 0 0-.25-.25ZM10.5 6V4a2.5 2.5 0 1 0-5 0v2Z")


def esc(t):
    return t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


for name, c in themes.items():
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
             f'font-family="{FONT}" role="img">',
             f'<rect x="0.5" y="0.5" width="{W-1}" height="{H-1}" rx="8" fill="{c["bg"]}" stroke="{c["border"]}"/>']
    for i, (label, main, enforced, sub) in enumerate(rows):
        y = 4 + i * RH
        t = y + 31  # baseline of the label and the requirement
        if i:
            parts.append(f'<line x1="{PAD}" x2="{W-PAD}" y1="{y}" y2="{y}" stroke="{c["line"]}"/>')
        parts.append(f'<text x="{PAD}" y="{t}" font-size="13" font-weight="600" fill="{c["label"]}" '
                     f'letter-spacing="0.4">{esc(label)}</text>')
        parts.append(f'<text x="150" y="{t}" font-size="16" font-weight="600" fill="{c["main"]}">{esc(main)}</text>')
        if enforced:  # "enforced" badge with a lock, right-aligned
            pw = 82
            px = W - PAD - pw
            parts.append(f'<rect x="{px}" y="{t-15}" width="{pw}" height="20" rx="10" fill="{c["pill_bg"]}"/>'
                         f'<path transform="translate({px+9} {t-11.5}) scale(0.75)" d="{LOCK}" fill="{c["pill_fg"]}"/>'
                         f'<text x="{px+24}" y="{t-1}" font-size="11.5" font-weight="600" '
                         f'fill="{c["pill_fg"]}">enforced</text>')
        if sub:
            parts.append(f'<text x="150" y="{y+54}" font-size="13.5" fill="{c["sub"]}">{esc(sub)}</text>')
    parts.append('</svg>')
    with open(os.path.join(OUT, f"requirements-{name}.svg"), "w") as f:
        f.write("\n".join(parts) + "\n")
print("wrote requirements-light.svg and requirements-dark.svg")
