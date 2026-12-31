# Builds the designed App Store screenshots from the plain ones, in the style of tanfaa.com: a dark
# background with the site's Islamic lattice and a soft green glow, a white IBM Plex title with one
# word in green, a calm subtitle, and the real screenshot in a device frame. The first image also
# carries "by Tanfaa". Rendered as HTML pages by Edge or Chrome headless (on Windows; Arabic needs a
# browser's text shaping). Runs locally, not on CI.
#
# Usage: py -I scripts/store-designs.py <kind> <plain screenshots dir with ar/ and en/> <out dir>
#   kind iphone:       iphone-6.3 (1206 × 2622), the size the owner uploads
#   kind duo-folded:   the Duo's outer screen (1398 × 2034)
#   kind duo-unfolded: the Duo's inner screen (2853 × 2007); the plain shots must already be upright
#                      (the run captures it turned on its side and 1 px short: rotate and resize first)
# e.g. py -I scripts/store-designs.py iphone app-store-screenshots/iphone-6.9 app-store-screenshots/designed
import html
import os
import re
import subprocess
import sys
import tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "Masebha", "Resources", "Fonts")
# Edge or Chrome: both draw the pages the same way.
BROWSER = next((path for path in (r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
                             r"C:\Program Files\Google\Chrome\Application\chrome.exe") if os.path.exists(path)), None)

# kind: canvas, outputs, title px, subtitle px, top padding, (frame padding, outer radius, inner radius).
KINDS = {
    # Drawn at 6.9" size, saved at the 6.3" size the owner uploads.
    "iphone": ((1320, 2868), {"iphone-6.3": (1206, 2622)}, 120, 52, 200, (22, 156, 134)),
    "duo-folded": ((1398, 2034), {"duo-folded": (1398, 2034)}, 104, 48, 120, (20, 110, 92)),
    "duo-unfolded": ((2853, 2007), {"duo-unfolded": (2853, 2007)}, 112, 54, 110, (22, 92, 72)),
}

BG = "#0B0F0D"
ACCENT = "#19D16A"
TITLE = "#E8EFE9"
SUB = "#A3B4AA"
MUTED = "#8C9B92"

# The Tanfaa mark (the bowl of ت with a seedling), as on tanfaa.com.
MARK = ('<svg viewBox="0 0 100 100" fill="currentColor"><g transform="translate(-0.5 -5)">'
        '<path d="M12 46C17 68 33 80 51 80C70 80 85 66 89 33C82 57 69 67 51 67C35 67 21 60 12 46Z"/>'
        '<path d="M0 0Q7.5-10 0-23Q-7.5-10 0 0Z" transform="translate(55 54) rotate(-20) scale(1.12)"/>'
        '<path d="M0 0Q7.5-10 0-23Q-7.5-10 0 0Z" transform="translate(55 54) rotate(48) scale(.86)"/>'
        '<rect x="53.3" y="52" width="3.4" height="16" rx="1.7"/></g></svg>')

# The site's lattice: eight-pointed stars joined by lines, small diamonds between (72-unit tile).
PATTERN = ('<svg class="pattern" width="100%" height="100%"><defs><pattern id="p" width="144" height="144" '
           'patternUnits="userSpaceOnUse"><g fill="none" stroke="currentColor" stroke-width="2" transform="scale(2)">'
           '<rect x="21" y="21" width="30" height="30"/><rect x="21" y="21" width="30" height="30" transform="rotate(45 36 36)"/>'
           '<path d="M36 0v14.8M36 57.2V72M0 36h14.8M57.2 36H72"/>'
           '<path d="M0 -6l6 6-6 6-6-6z"/><path d="M72 -6l6 6-6 6-6-6z"/><path d="M0 66l6 6-6 6-6-6z"/><path d="M72 66l6 6-6 6-6-6z"/>'
           '</g></pattern></defs><rect width="100%" height="100%" fill="url(#p)"/></svg>')

# name: (Arabic, English); each (title with **accent**, subtitle, supporter tag or None).
# Never a price or "free" in these texts: Apple rejects that in screenshots (guideline 2.3.7).
SPECS = {
    "1-list": (("سبّح **بهدوء**.", "مسبحة إلكترونية بلا إعلانات", None),
               ("Dhikr, **calmly**.", "A tasbeeh counter with no ads.", None)),
    "2-counter": (("اضغط **في أي مكان**", "يحسب لك الدورات والمجموع وعدد اليوم", None),
                  ("Tap **anywhere**", "Loops, totals and today's count, kept for you.", None)),
    "3-auto-count": (("تسبيح **تلقائي**", "يعدّ عنك بالسرعة التي تختارها", None),
                     ("**Auto**-Count", "It counts for you, at your own pace.", None)),
    "4-wird": (("وردك **اليومي**", "أذكار الصباح والمساء، وتقدّمك كل يوم", "للداعمين"),
               ("Your daily **wird**", "Morning and evening adhkar, and your progress.", "For supporters")),
    "5-themes": (("على **ذوقك**", "ثيمات وألوان وخطوط", None),
                 ("Make it **yours**", "Themes, colors and fonts.", None)),
    "6-theme-counter": (("ثيمات **حصرية**", "وخطوط مميزة", "للداعمين"),
                        ("Exclusive **themes**", "and beautiful fonts.", "For supporters")),
    "7-settings": (("كل تفصيل **كما تريد**", "اهتزاز، صوت، تذكير يومي، ونسخ احتياطي", None),
                   ("Every detail, **yours**", "Vibration, sound, a daily reminder and backup.", None)),
    # iPhone only. The owner chose the Arabic power-saving screenshot for both languages (it is
    # almost black; the tour's A20).
    "8-dark-screen": (("شاشة **سوداء**", "لحفظ الطاقة وتجنّب الرياء", None),
                      ("**Dark** screen", "Save battery and avoid riya.", None)),
}


def url(path):
    return "file:///" + os.path.abspath(path).replace("\\", "/")


def accent(text):
    return re.sub(r"\*\*(.+?)\*\*", r'<span class="acc">\1</span>', html.escape(text))


def device(shot, frame, height="100%"):
    pad, outer, inner = frame
    return (f'<div class="phone" style="height: {height}; padding: {pad}px; border-radius: {outer}px; align-self: center">'
            f'<img src="{url(shot)}" style="border-radius: {inner}px"></div>')


def page(kind, lang, shot, title, subtitle, tag, hero, devices=None):
    (w, h), _, title_px, sub_px, top_px, frame = KINDS[kind]
    devices = devices or device(shot, frame)
    rtl = lang == "ar"
    brand = "من تنفع" if rtl else "by Tanfaa"
    by = f'<div class="by"><span class="mark">{MARK}</span>{brand}</div>' if hero else ""
    tg = f'<div class="tag">{html.escape(tag)}</div>' if tag else ""
    glow = int(max(w, h) * 0.6)
    return f"""<!doctype html><html lang="{lang}" dir="{'rtl' if rtl else 'ltr'}"><head><meta charset="utf-8"><style>
@font-face {{ font-family: P; src: url('{url(os.path.join(FONTS, "ibmplexsansarabic_bold.ttf"))}'); font-weight: 700; }}
@font-face {{ font-family: P; src: url('{url(os.path.join(FONTS, "ibmplexsansarabic_regular.ttf"))}'); font-weight: 400; }}
@font-face {{ font-family: P; src: url('{url(os.path.join(FONTS, "ibmplexsansarabic_medium.ttf"))}'); font-weight: 500; }}
html, body {{ margin: 0; width: {w}px; height: {h}px; overflow: hidden; background: {BG}; font-family: P; }}
body {{ position: relative; display: flex; flex-direction: column; }}
.pattern {{ position: absolute; inset: 0; color: {ACCENT}; opacity: .07;
            -webkit-mask-image: linear-gradient(to bottom, #000 0%, rgba(0,0,0,.5) 35%, transparent 70%); }}
.glow {{ position: absolute; left: 50%; top: 62%; width: {glow}px; height: {glow}px; transform: translate(-50%, -50%);
         background: radial-gradient(circle, rgba(25,209,106,.22) 0%, rgba(25,209,106,.08) 38%, transparent 66%); }}
.top {{ position: relative; padding: {top_px}px 96px 0; text-align: center; }}
.title {{ color: {TITLE}; font-weight: 700; font-size: {title_px + (4 if rtl else 0)}px; line-height: 1.18;
          letter-spacing: {0 if rtl else -1}px; }}
.acc {{ color: {ACCENT}; }}
.sub {{ color: {SUB}; font-weight: 400; font-size: {sub_px}px; line-height: 1.45; margin-top: 24px; }}
.tag {{ display: inline-block; margin-top: 28px; padding: 6px 34px 12px; border-radius: 60px; font-weight: 500;
        font-size: {int(sub_px * 0.8)}px; color: {ACCENT}; background: rgba(25,209,106,.10);
        border: 2px solid rgba(25,209,106,.45); }}
.by {{ margin-top: 28px; color: {MUTED}; font-size: {int(sub_px * 0.78)}px; font-weight: 500; display: flex;
       align-items: center; justify-content: center; gap: 14px; }}
.mark {{ width: {int(sub_px * 1.08)}px; height: {int(sub_px * 1.08)}px; color: {ACCENT}; display: inline-flex; }}
.mark svg {{ width: 100%; height: 100%; }}
.wrap {{ position: relative; flex: 1; min-height: 0; display: flex; justify-content: center; align-items: flex-start;
         gap: 120px; padding: 80px 0 100px; }}
.phone {{ box-sizing: border-box; background: #151816;
          box-shadow: inset 0 0 0 3px #2B302C, 0 0 0 2px #050605, 0 50px 120px rgba(0,0,0,.65), 0 0 160px rgba(25,209,106,.12); }}
.phone img {{ display: block; height: 100%; width: auto; }}
</style></head><body>
{PATTERN}<div class="glow"></div>
<div class="top"><div class="title">{accent(title)}</div><div class="sub">{html.escape(subtitle)}</div>{tg}{by}</div>
<div class="wrap">{devices}</div>
</body></html>"""


# The unfolded Duo's counter says what the big screen brings.
OVERRIDES = {
    "duo-unfolded": {
        "2-counter": (("شاشة أكبر، **حلقة أكبر**", "اضغط في أي مكان للتسبيح", None),
                      ("Bigger screen, **bigger ring**", "Tap anywhere to count.", None)),
    },
}

# The folded and unfolded screens side by side, on the same count (kept while folding: DuoFoldTests).
PAIR = (("اطوِه أو افتحه، **يبقى عدّك**", "الذكر نفسه والأرقام نفسها على الشاشتين"),
        ("Fold or unfold, **your count stays**", "Same dhikr, same numbers, on both screens."))


def render(page_html, path_stem, w, h):
    with open(path_stem + ".html", "w", encoding="utf-8") as f:
        f.write(page_html)
    # Its own empty profile: the owner's open browser is not touched.
    subprocess.run([BROWSER, "--headless=new", f"--user-data-dir={os.path.dirname(path_stem)}/profile", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
                    "--force-device-scale-factor=1", f"--window-size={w},{h}", f"--screenshot={path_stem}.png",
                    url(path_stem + ".html")],
                   check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
    return Image.open(path_stem + ".png").convert("RGB")


def pair(folded, unfolded, out, name="fold-unfold"):
    """Usage: store-designs.py duo-pair <plain duo-folded dir> <plain duo-unfolded dir> <out dir>"""
    (w, h) = KINDS["duo-unfolded"][0]
    work = tempfile.mkdtemp(prefix="store-designs-")
    for lang, (title, subtitle) in zip(("ar", "en"), PAIR):
        shots = [device(os.path.join(folded, lang, "2-counter.png"), KINDS["duo-folded"][5], "1220px"),
                 device(os.path.join(unfolded, lang, "2-counter.png"), KINDS["duo-unfolded"][5], "1220px")]
        image = render(page("duo-unfolded", lang, None, title, subtitle, None, False, devices="".join(shots)),
                       os.path.join(work, lang), w, h)
        folder = os.path.join(out, "duo-pair", lang)
        os.makedirs(folder, exist_ok=True)
        image.save(os.path.join(folder, name + ".png"), optimize=True)
        print("duo-pair", lang, image.size)


def main():
    if sys.argv[1] == "duo-pair":
        pair(sys.argv[2], sys.argv[3], sys.argv[4])
        return
    kind, screens, out = sys.argv[1], sys.argv[2], sys.argv[3]
    (w, h), outputs = KINDS[kind][0], KINDS[kind][1]
    work = tempfile.mkdtemp(prefix="store-designs-")
    for lang in ("ar", "en"):
        for index, (name, (ar, en)) in enumerate(SPECS.items()):
            ar, en = OVERRIDES.get(kind, {}).get(name, (ar, en))
            title, subtitle, tag = ar if lang == "ar" else en
            shot = os.path.join(screens, lang, name + ".png")
            if not os.path.exists(shot):
                print("missing", shot)
                continue
            image = render(page(kind, lang, shot, title, subtitle, tag, hero=index == 0),
                           os.path.join(work, f"{lang}-{name}"), w, h)
            for size, dims in outputs.items():
                folder = os.path.join(out, size, lang)
                os.makedirs(folder, exist_ok=True)
                (image if image.size == dims else image.resize(dims, Image.LANCZOS)).save(
                    os.path.join(folder, name + ".png"), optimize=True)
            print(kind, lang, name, image.size)


if __name__ == "__main__":
    main()
