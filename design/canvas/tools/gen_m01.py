import math, random, pathlib
random.seed(26)
HERE = pathlib.Path(__file__).parent
N = 30
cols = ["#F5B83D", "#0E7A57", "#3DDC97", "#F4F1EA", "#3DDC97", "#F5B83D"]
parts = []
for i in range(N):
    th = 2 * math.pi * i / N
    rx, ry = 91 * math.cos(th), 91 * math.sin(th)
    a = th + random.uniform(-0.9, 0.9)
    r = random.uniform(125, 185)
    sx, sy = r * math.cos(a), r * math.sin(a)
    s = random.choice([6, 7, 8, 9, 10, 12])
    c = cols[i % len(cols)]
    d = round(random.uniform(0, 0.12), 3)
    parts.append('<i class="m1-p" style="--sx:%.1fpx;--sy:%.1fpx;--rx:%.1fpx;--ry:%.1fpx;width:%dpx;height:%dpx;margin:-%gpx 0 0 -%gpx;background:%s;animation-delay:%ss"></i>'
                 % (sx, sy, rx, ry, s, s, s / 2, s / 2, c, d))


def letters(word, start, cls=""):
    return "".join('<span class="m1-lm"><span class="m1-l%s" style="animation-delay:%.3fs">%s</span></span>'
                   % (cls, (start + k) * 0.045, ch) for k, ch in enumerate(word))


SL = ['<path fill="#F5B83D" d="M 42.33 188.75 A 224 224 0 0 1 364.13 59.83 L 194.80 285.60 A 14 14 0 0 1 175.20 288.40 Z"></path>',
      '<path fill="#0E7A57" d="M 270.68 277.75 L 368.00 449.99 A 224 224 0 0 1 32.05 251.04 L 175.20 358.40 A 28 28 0 0 0 214.40 352.80 Z"></path>',
      '<path fill="#3DDC97" d="M 409.41 92.78 A 224 224 0 0 1 368.00 449.99 L 269.48 279.35 Z"></path>']
rings = "".join('<span class="m1-ring" style="width:%dpx;height:%dpx;margin:-%dpx 0 0 -%dpx"></span>' % (w, w, w // 2, w // 2)
                for w in (300, 420, 560, 720))

tpl = (HERE / "m01_template.html").read_text(encoding="utf-8")
out = (tpl.replace("__RINGS__", rings)
          .replace("__PARTS__", "\n          ".join(parts))
          .replace("__CLIP__", "".join(SL))
          .replace("__SL0__", SL[0]).replace("__SL1__", SL[1]).replace("__SL2__", SL[2])
          .replace("__COTA__", letters("Cota", 0))
          .replace("__CERTA__", letters("Certa", 5, " m1-l--mint")))
(HERE.parent / "project" / "M01-Anim-Logo.dc.html").write_text(out, encoding="utf-8")
print("ok", len(out))
