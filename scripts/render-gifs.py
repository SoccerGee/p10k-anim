#!/usr/bin/env python3
"""Render a GIF per style (and a combined showcase) from the real plugin frames.

Frames/colors/bg/fps are extracted by running each style function in zsh, so the
GIFs always match the code. Requires Pillow and a Nerd Font (MesloLGS NF).
Usage: python3 scripts/render-gifs.py [style ...]
"""
import json, os, subprocess, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLUGIN = os.path.join(ROOT, "p10k-anim.plugin.zsh")
OUT = os.path.join(ROOT, "assets")
FONT_CANDIDATES = [
    os.path.expanduser("~/Library/Fonts/MesloLGS NF Regular.ttf"),
    "/Library/Fonts/MesloLGS NF Regular.ttf",
    "/usr/share/fonts/truetype/meslo/MesloLGS NF Regular.ttf",
]

def load_styles():
    script = r'''
    typeset -gA _p10k_anim_styles
    source <(sed -n '/^_p10k_anim_styles\[/,/^}/p' %s)
    emit() {
      local s frames colors bg fps
      for s in ${(ko)_p10k_anim_styles}; do
        _p10k_anim_style_$s
        print -r -- "$s|||$bg|||$fps|||${#frames}|||${(j:^^^:)frames}|||${colors[*]}"
      done
    }
    emit''' % PLUGIN
    out = subprocess.run(["zsh", "-c", script], capture_output=True, text=True, check=True).stdout
    styles = {}
    for line in out.splitlines():
        name, bg, fps, n, frames, colors = line.split("|||")
        styles[name] = dict(bg=int(bg), fps=int(fps),
                            frames=frames.split("^^^")[:int(n)],
                            colors=[int(c) for c in colors.split()])
    return styles

def xterm256(n):
    base = [(0,0,0),(205,0,0),(0,205,0),(205,205,0),(0,0,238),(205,0,205),(0,205,205),(229,229,229),
            (127,127,127),(255,0,0),(0,255,0),(255,255,0),(92,92,255),(255,0,255),(0,255,255),(255,255,255)]
    if n < 16: return base[n]
    if n < 232:
        n -= 16; r, g, b = n // 36, (n // 6) % 6, n % 6
        return tuple(0 if v == 0 else 55 + 40 * v for v in (r, g, b))
    v = 8 + 10 * (n - 232); return (v, v, v)

FALLBACK_FONTS = [  # for glyphs the Nerd Font lacks (braille, half-width katakana, ...)
    "/System/Library/Fonts/Apple Braille.ttf",
    "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
    "/System/Library/Fonts/Apple Symbols.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
    "/usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf",
]
_font_cache = {}
def font(size):
    for p in FONT_CANDIDATES:
        if os.path.exists(p): return ImageFont.truetype(p, size)
    sys.exit("MesloLGS NF not found; install a Nerd Font or edit FONT_CANDIDATES")

def _fallbacks(size):
    key = ("fb", size)
    if key not in _font_cache:
        _font_cache[key] = [ImageFont.truetype(p, size) for p in FALLBACK_FONTS if os.path.exists(p)]
    return _font_cache[key]

def has_glyph(fnt, ch):
    """True if fnt renders ch as something other than its .notdef box."""
    key = (id(fnt), ch)
    if key not in _font_cache:
        a = bytes(fnt.getmask(ch)); b = bytes(fnt.getmask("\U0010FFFD"))
        _font_cache[key] = a != b and any(a)
    return _font_cache[key]

def draw_cells(d, x, cy, text, fnt, fill):
    """Draw text one monospace cell at a time, falling back per glyph."""
    cw = fnt.getlength("M")
    for ch in text:
        f = fnt if (ch == " " or has_glyph(fnt, ch)) else next((g for g in _fallbacks(fnt.size) if has_glyph(g, ch)), fnt)
        d.text((x + cw / 2, cy), ch, font=f, fill=fill, anchor="mm")
        x += cw

TERM_BG = (30, 30, 46)     # dark terminal ground
DIR_BG, DIR_FG = xterm256(4), xterm256(254)

def render_style(name, st, scale=2):
    fnt = font(18 * scale)
    pad, h = 10 * scale, 34 * scale
    cw = fnt.getlength("M")
    width_cells = max(len(f) for f in st["frames"])
    seg_w = int(cw * width_cells + pad * 2)
    dir_text = "  ~/code/p10k-anim "
    dir_w = int(fnt.getlength(dir_text) + pad)
    arrow = int(h * 0.5)
    W = seg_w + arrow + dir_w + arrow + 24 * scale
    frames_img = []
    ticks = len(st["frames"]) * len(st["colors"])
    ticks = min(ticks, 60) if ticks % len(st["frames"]) == 0 else len(st["frames"]) * 3
    ticks = max(ticks, len(st["frames"]) * 2)
    for i in range(ticks):
        im = Image.new("RGB", (W, h + 16 * scale), TERM_BG)
        d = ImageDraw.Draw(im)
        y0 = 8 * scale
        bg = xterm256(st["bg"]); fg = xterm256(st["colors"][i % len(st["colors"])])
        # anim segment
        d.rectangle([0, y0, seg_w, y0 + h], fill=bg)
        d.polygon([(seg_w, y0), (seg_w + arrow, y0 + h // 2), (seg_w, y0 + h)], fill=bg)
        txt = st["frames"][i % len(st["frames"])]
        draw_cells(d, pad, y0 + h // 2, txt, fnt, fg)
        # dir segment
        x = seg_w + arrow
        d.rectangle([x, y0, x + dir_w, y0 + h], fill=DIR_BG)
        d.polygon([(x + dir_w, y0), (x + dir_w + arrow, y0 + h // 2), (x + dir_w, y0 + h)], fill=DIR_BG)
        d.text((x + pad // 2, y0 + h // 2), dir_text, font=fnt, fill=DIR_FG, anchor="lm")
        frames_img.append(im.quantize(colors=64, method=Image.Quantize.FASTOCTREE))
    dur = int(1000 / st["fps"])
    path = os.path.join(OUT, f"{name}.gif")
    frames_img[0].save(path, save_all=True, append_images=frames_img[1:], duration=dur, loop=0, optimize=False)
    return path, W, h + 16 * scale

def render_showcase(styles, scale=2, cols=1, out_name="showcase"):
    fnt = font(18 * scale); lab = font(14 * scale)
    pad, h, gap = 10 * scale, 34 * scale, 10 * scale
    label_w = 90 * scale
    names = list(styles)
    ticks = 40; fps = 10
    rows = -(-len(names) // cols)
    col_w = label_w + int(fnt.getlength("M") * 6 + pad * 2) + int(h * 0.5) + 30 * scale
    W = col_w * cols
    H = gap + rows * (h + gap)
    frames = []
    for t in range(ticks):
        im = Image.new("RGB", (W, H), TERM_BG); d = ImageDraw.Draw(im)
        for idx, name in enumerate(names):
            r, c = idx % rows, idx // rows
            st = styles[name]; y0 = gap + r * (h + gap); x_off = c * col_w
            # advance this style's own clock at its own fps relative to 10fps master
            i = int(t * st["fps"] / fps)
            bg = xterm256(st["bg"]); fg = xterm256(st["colors"][i % len(st["colors"])])
            d.text((x_off + pad, y0 + h // 2), name, font=lab, fill=(160, 160, 180), anchor="lm")
            cells = max(len(f) for f in st["frames"])
            seg_w = int(fnt.getlength("M") * cells + pad * 2)
            x = x_off + label_w
            d.rectangle([x, y0, x + seg_w, y0 + h], fill=bg)
            d.polygon([(x + seg_w, y0), (x + seg_w + h // 2, y0 + h // 2), (x + seg_w, y0 + h)], fill=bg)
            draw_cells(d, x + pad, y0 + h // 2, st["frames"][i % len(st["frames"])], fnt, fg)
        frames.append(im.quantize(colors=128, method=Image.Quantize.FASTOCTREE))
    path = os.path.join(OUT, f"{out_name}.gif")
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=int(1000 / fps), loop=0)
    return path

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    styles = load_styles()
    want = sys.argv[1:] or list(styles)
    for n in want:
        p, w, h = render_style(n, styles[n]); print(f"{p}  {w}x{h}  {len(styles[n]['frames'])} frames @ {styles[n]['fps']}fps")
    if not sys.argv[1:]:
        print(render_showcase(styles))
        print(render_showcase(styles, cols=2, out_name="showcase-wide"))
