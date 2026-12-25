"""Render captured terminal output as a terminal-style PNG (evidence screenshots).

usage: python term2png.py OUT.png "Title" "$ command" FILE [FILE ...] [--grep REGEX] [--max N]
The text is the real captured output; only selection (grep / max lines) is applied.
"""
import re
import sys
import textwrap

from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
BG, BAR, FG, DIM, PROMPT, OK, BAD = "#1e1f22", "#2b2d31", "#d4d4d4", "#8a8f98", "#6cb6ff", "#7ee787", "#ff7b72"
ANSI = re.compile(r"\x1b\[[0-9;]*m")


def render(out, title, lines, width_chars=118):
    f = ImageFont.truetype(FONT, 15)
    fb = ImageFont.truetype(BOLD, 15)
    wrapped = []
    for ln in lines:
        ln = ANSI.sub("", ln.rstrip("\n"))
        wrapped += textwrap.wrap(ln, width_chars, replace_whitespace=False, drop_whitespace=False) or [""]
    lh, pad, bar = 21, 18, 34
    w = int(f.getlength("M") * width_chars) + 2 * pad
    h = bar + pad + lh * len(wrapped) + pad
    img = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, bar], fill=BAR)
    for i, c in enumerate(("#ff5f57", "#febc2e", "#28c840")):
        d.ellipse([14 + i * 20, 11, 26 + i * 20, 23], fill=c)
    d.text((80, 8), title, font=fb, fill=DIM)
    y = bar + pad
    for ln in wrapped:
        col = FG
        if ln.startswith("$ "):
            col = PROMPT
        elif re.search(r"\b(PASS(ED)?|passed|Completed successfully|OK)\b", ln) and not re.search(r"\b(FAIL|ERROR)=[1-9]", ln):
            col = OK
        elif re.search(r"\b(FAIL(ED)?|ERROR|Traceback)\b", ln) and not re.search(r"(ERROR|FAIL)=0", ln):
            col = BAD
        d.text((pad, y), ln, font=fb if ln.startswith("$ ") else f, fill=col)
        y += lh
    img.save(out)


if __name__ == "__main__":
    args = sys.argv[1:]
    grep, mx, width = None, 60, 118
    if "--width" in args:
        i = args.index("--width"); width = int(args[i + 1]); del args[i:i + 2]
    if "--grep" in args:
        i = args.index("--grep"); grep = re.compile(args[i + 1]); del args[i:i + 2]
    if "--max" in args:
        i = args.index("--max"); mx = int(args[i + 1]); del args[i:i + 2]
    out, title, cmd, *files = args
    lines = [cmd] if cmd else []
    for fn in files:
        body = open(fn, encoding="utf-8", errors="replace").read().splitlines()
        if grep:
            body = [b for b in body if grep.search(b)]
        lines += body[:mx]
    render(out, title, lines, width)
