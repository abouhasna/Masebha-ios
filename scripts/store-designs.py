# Builds the designed App Store screenshots (the owner's Play Store style: grey background, green
# title, highlighted words, the phone below) from the plain ones, by rendering HTML pages with Edge
# headless (on Windows; Arabic needs Edge's text shaping). Runs locally, not on CI.
# Usage: py -I scripts/store-designs.py app-store-screenshots/iphone-6.9 Masebha/Resources/Fonts <out dir>
import os, subprocess, sys, html
from PIL import Image

screens, fonts, out = sys.argv[1:4]
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
W, H = 1320, 2868
GREEN = "#1A8000"
BG = "#EAE5E5"

# name: (ar title lines, ar highlight, ar tag), (en ...)
SPECS = {
    "1-list": ((["كل أذكارك", "في مكان واحد"], "أضف • عدّل • رتّب", None),
               (["All your adhkar", "in one place"], "Add • Edit • Reorder", None)),
    "2-counter": ((["اضغط في أي مكان", "على الشاشة"], None, None),
                  (["Tap Anywhere", "to Count"], None, None)),
    "3-auto-count": ((["تسبيح تلقائي"], "بدون الحاجة للنقر على الشاشة", None),
                     (["Auto-Count"], "without tapping the screen", None)),
    "4-wird": ((["وردك اليومي"], "أذكار الصباح والمساء وغيرها", "للداعمين"),
               (["Your Daily Wird"], "morning, evening adhkar and more", "For supporters")),
    "5-themes": ((["اجعله على ذوقك"], "ثيمات وألوان وخطوط", None),
                 (["Make it YOURS"], "themes, colors and fonts", None)),
    "6-theme-counter": ((["ثيمات وخطوط مميزة"], "للداعمين", None),
                        (["Exclusive themes", "& fonts"], "for supporters", None)),
    "7-settings": ((["إعدادات متنوعة"], "اهتزاز، صوت، تذكير يومي|ونسخ احتياطي", None),
                   (["Many settings"], "vibration, sound, reminder, backup", None)),
}

def font_url(name):
    return "file:///" + os.path.abspath(os.path.join(fonts, name)).replace("\\", "/")

def page(lang, shot, lines, highlight, tag):
    rtl = lang == "ar"
    title = "<br>".join(html.escape(l) for l in lines)
    hl = ('<div class="hl">' + "<br>".join(f"<span>{html.escape(part)}</span>" for part in highlight.split("|")) + "</div>") if highlight else ""
    tg = f'<div class="tag">{html.escape(tag)}</div>' if tag else ""
    img = "file:///" + os.path.abspath(shot).replace("\\", "/")
    return f"""<!doctype html><html lang="{lang}" dir="{'rtl' if rtl else 'ltr'}"><head><meta charset="utf-8">
<style>
@font-face {{ font-family: T; src: url('{font_url("cairo_bold.ttf")}'); font-weight: 700; }}
@font-face {{ font-family: T; src: url('{font_url("cairo_medium.ttf")}'); font-weight: 500; }}
html, body {{ margin: 0; width: {W}px; height: {H}px; overflow: hidden; background: {BG}; }}
body {{ display: flex; flex-direction: column; }}
.top {{ padding: 150px 80px 0; text-align: center; font-family: T; color: {GREEN}; }}
.title {{ font-weight: 700; font-size: 112px; line-height: 1.25; }}
.hl {{ margin-top: 22px; line-height: 1.55; }}
.hl span {{ background: {GREEN}; color: #fff; font-weight: 500; font-size: 72px; padding: 2px 30px 8px;
           border-radius: 10px; -webkit-box-decoration-break: clone; box-decoration-break: clone; }}
.tag {{ display: inline-block; margin-top: 30px; border: 5px solid {GREEN}; color: {GREEN}; font-weight: 700;
        font-size: 58px; padding: 0 34px 6px; border-radius: 60px; }}
.wrap {{ flex: 1; min-height: 0; display: flex; justify-content: center; padding: 80px 0 120px; }}
.phone {{ height: 100%; box-sizing: border-box; border: 24px solid #121212; border-radius: 150px; overflow: hidden;
          background: #000; box-shadow: 0 40px 80px rgba(0,0,0,.28); }}
.phone img {{ display: block; height: 100%; width: auto; }}
</style></head><body>
<div class="top"><div class="title">{title}</div>{hl}{tg}</div>
<div class="wrap"><div class="phone"><img src="{img}"></div></div>
</body></html>"""

os.makedirs(out, exist_ok=True)
for lang in ("ar", "en"):
    for name, (ar, en) in SPECS.items():
        lines, highlight, tag = ar if lang == "ar" else en
        shot = os.path.join(screens, lang, name + ".png")
        if not os.path.exists(shot):
            print("missing", shot); continue
        html_path = os.path.abspath(os.path.join(out, f"{lang}-{name}.html"))
        with open(html_path, "w", encoding="utf-8") as f:
            f.write(page(lang, shot, lines, highlight, tag))
        png = os.path.abspath(os.path.join(out, f"{lang}-{name}.png"))
        subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
                        "--force-device-scale-factor=1", f"--window-size={W},{H}", f"--screenshot={png}",
                        "file:///" + html_path.replace("\\", "/")], check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
        print(lang, name, Image.open(png).size if os.path.exists(png) else "NOT RENDERED")
