#!/usr/bin/env python3
"""Builds La Taverne's web guide (site/) from content/<lang>/<page>.md.

The site is plain static HTML: these pages are written over at each build, so edit content/ (README.md
beside this file). Needs: pip install markdown pillow (pillow: the pictures' sizes).

Usage, from the repo root: python site-src/build.py site-src/content site
"""
import html
import re
import sys
from pathlib import Path

import markdown

VERSION = "2.0.0"
DOMAIN = "https://lataverne.oylex.com"
CURSEFORGE = "https://www.curseforge.com/wow/addons/la-taverne"
WOWUP = "https://wowup.io/addons/2798027"
GITHUB = "https://github.com/Oylex/la-taverne"
ISSUES = "https://github.com/Oylex/la-taverne/issues"

PAGES = ["index", "quick", "guide", "officers", "help", "news"]
SIDE_PAGES = {"guide", "officers", "help"}

T = {
    "fr": {
        "nav": {"index": "Accueil", "quick": "Guide rapide", "guide": "Guide", "officers": "Officiers", "help": "Aide", "news": "Nouveautés"},
        "other": "en", "other_name": "English", "menu": "Menu", "sections": "Sur cette page",
        "screenshot": "Capture à venir",
        "foot_version": "Version actuelle : La Taverne {v} pour WoW Forever.",
        "foot_credits": "Merci à FlisherOfatale et NuCl34R pour leurs contributions, à Sadance (GuildUnion) pour l'approche du chat allié, et à Jimmy Gilbert (Coach Techno) pour la vidéo.",
        "foot_license": "Le code de La Taverne est sous licence MIT. Les noms « La Taverne » et « Nation du Québec » et le logo du lynx appartiennent à la guilde Nation du Québec, tous droits réservés.",
        "foot_wow": "World of Warcraft est une marque de Blizzard Entertainment. Ce site n'est pas affilié à Blizzard.",
        "skip": "Aller au contenu",
    },
    "en": {
        "nav": {"index": "Home", "quick": "Quick guide", "guide": "Guide", "officers": "Officers", "help": "Help", "news": "What's new"},
        "other": "fr", "other_name": "Français", "menu": "Menu", "sections": "On this page",
        "screenshot": "Screenshot coming",
        "foot_version": "Current version: La Taverne {v} for WoW Forever.",
        "foot_credits": "Thanks to FlisherOfatale and NuCl34R for their contributions, to Sadance (GuildUnion) for the allied chat approach, and to Jimmy Gilbert (Coach Techno) for the video.",
        "foot_license": "La Taverne's code is under the MIT license. The names \"La Taverne\" and \"Nation du Québec\" and the lynx logo belong to the Nation du Québec guild, all rights reserved.",
        "foot_wow": "World of Warcraft is a trademark of Blizzard Entertainment. This site isn't affiliated with Blizzard.",
        "skip": "Skip to content",
    },
}

# !shot name | caption | description for screen readers (the caption when left out)
SHOT_RE = re.compile(r"^!shot(-small)?\s+(\S+)\s*(?:\|\s*([^|\n]*?)\s*)?(?:\|\s*(.*))?$", re.M)


SHOTS_LANG = "fr"
SITE = None  # set in build(): used to read each screenshot's size


def shot_size(lang, name):
    """width/height attributes, so the page doesn't jump while pictures load (anchors stay right)."""
    if SITE is None:
        return ""
    for l in (SHOTS_LANG,):
        f = SITE / "img" / l / f"{name}.webp"
        if f.exists():
            try:
                from PIL import Image
                w, h = Image.open(f).size
                return f' width="{w}" height="{h}"'
            except Exception:
                return ""
    return ""


def shot_html(lang, name, caption, alt="", small=False, link=True):
    t = T[lang]
    # One set of screenshots, from the French client, for both languages (user, 2026-12-12).
    src = f"../img/{SHOTS_LANG}/{name}.webp"
    alt = html.escape(alt or caption, quote=True)
    missing = html.escape(f"{t['screenshot']}\n{SHOTS_LANG}/{name}", quote=True)
    cls = "shot small" if small else "shot"
    img = f'<img src="{src}" alt="{alt}"{shot_size(lang, name)} loading="lazy">'
    frame = (f'<a class="frame" href="{src}" data-missing="{missing}">{img}</a>' if link
             else f'<span class="frame" data-missing="{missing}">{img}</span>')
    cap = f"<figcaption>{html.escape(caption)}</figcaption>" if caption else ""
    return f'<figure class="{cls}">{frame}{cap}</figure>'


def expand_shots(lang, text):
    def rep(m):
        return "\n" + shot_html(lang, m.group(2), (m.group(3) or "").strip(), (m.group(4) or "").strip(), small=bool(m.group(1))) + "\n"
    text = SHOT_RE.sub(rep, text)
    # Card shots (no link): {{card-shot name | description}}
    return re.sub(r"\{\{card-shot (\S+) \| (.*?)\}\}", lambda m: shot_html(lang, m.group(1), "", m.group(2), link=False), text)


def french_spaces(page_html):
    """French: a space that never breaks before : ; ! ? » and after «, in the text (not in tags or code)."""
    out, code = [], 0
    for part in re.split(r"(<[^>]+>)", page_html):
        if part.startswith("<"):
            if re.match(r"<(code|pre|script)\b", part):
                code += 1
            elif re.match(r"</(code|pre|script)>", part):
                code -= 1
        elif not code:
            part = re.sub(r" (?=[:;!?»])", "\u00a0", part).replace("« ", "«\u00a0")
        out.append(part)
    return "".join(out)


def side_menu(lang, body_html):
    items = []
    for m in re.finditer(r'<h([23])([^>]*)>(.*?)</h\1>', body_html):
        level, attrs, title = m.groups()
        idm = re.search(r'id="([^"]+)"', attrs)
        if not idm or (level == "3" and "data-menu" not in attrs):
            continue
        hid = idm.group(1)
        title = re.sub(r"<[^>]+>", "", title)
        cls = ' class="sub"' if level == "3" else ""
        items.append(f'<a href="#{hid}"{cls}>{title}</a>')
    t = T[lang]
    return (f'<aside class="side"><details open><summary>{t["sections"]}</summary><nav aria-label="{t["sections"]}">'
            f'<div class="side-title">{t["sections"]}</div>' + "".join(items) + "</nav></details></aside>")


def page(lang, name, meta, body_html):
    t = T[lang]
    other = t["other"]
    nav = "".join(
        f'<a href="{p}.html"' + (' aria-current="page"' if p == name else "") + f'>{t["nav"][p]}</a>'
        for p in PAGES
    )
    title = meta.get("title", "La Taverne")
    desc = meta.get("description", "")
    url = f"{DOMAIN}/{lang}/{name}.html" if name != "index" else f"{DOMAIN}/{lang}/"
    alt_url = f"{DOMAIN}/{other}/{name}.html" if name != "index" else f"{DOMAIN}/{other}/"
    main_inner = body_html
    if name in SIDE_PAGES:
        main_inner = f'<div class="with-side">{side_menu(lang, body_html)}<div class="content">{body_html}</div></div>'
    elif name == "quick":
        main_inner = f'<div class="quick">{body_html}</div>'
    elif name != "index":
        main_inner = f'<div class="content">{body_html}</div>'
    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<meta name="description" content="{html.escape(desc, quote=True)}">
<link rel="canonical" href="{url}">
<link rel="alternate" hreflang="{lang}" href="{url}">
<link rel="alternate" hreflang="{other}" href="{alt_url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="La Taverne">
<meta property="og:title" content="{html.escape(title, quote=True)}">
<meta property="og:description" content="{html.escape(desc, quote=True)}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{DOMAIN}/img/og.jpg">
<meta property="og:locale" content="{'fr_CA' if lang == 'fr' else 'en_US'}">
<meta name="theme-color" content="#1b140f">
<link rel="icon" href="../favicon.ico" sizes="32x32">
<link rel="icon" href="../img/icon.png" type="image/png">
<link rel="stylesheet" href="../css/site.css">
<script src="../js/site.js" defer></script>
</head>
<body>
<header class="site-head">
<div class="inner">
<a class="brand" href="index.html"><img src="../img/logo.webp" alt="" width="40" height="40">La Taverne</a>
<button class="menu-btn" type="button" aria-expanded="false" aria-label="{t['menu']}">☰</button>
<nav class="top-nav" aria-label="{t['menu']}">{nav}<a class="lang" href="../{other}/{name}.html" hreflang="{other}" lang="{other}">{t['other_name']}</a></nav>
</div>
</header>
<main id="main">
{main_inner}
</main>
<footer class="site-foot">
<div class="inner">
<p class="links"><a href="{CURSEFORGE}">CurseForge</a><a href="{WOWUP}">WowUp</a><a href="{GITHUB}">GitHub</a><a href="../{other}/{name}.html" hreflang="{other}" class="lang-foot">{t['other_name']}</a></p>
<p>{t['foot_version'].format(v=VERSION)}</p>
<p>{t['foot_credits']}</p>
<p>{t['foot_license']}</p>
<p>{t['foot_wow']}</p>
</div>
</footer>
</body>
</html>
"""


def read_meta(text):
    meta = {}
    if text.startswith("---\n"):
        head, text = text[4:].split("\n---\n", 1)
        for line in head.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                meta[k.strip()] = v.strip()
    return meta, text


def build(content: Path, site: Path):
    global SITE
    SITE = site
    for lang in ("fr", "en"):
        for name in PAGES:
            src = content / lang / f"{name}.md"
            meta, text = read_meta(src.read_text(encoding="utf-8"))
            text = text.replace("{{VERSION}}", VERSION).replace("{{CURSEFORGE}}", CURSEFORGE) \
                .replace("{{WOWUP}}", WOWUP).replace("{{GITHUB}}", GITHUB).replace("{{ISSUES}}", ISSUES)
            text = expand_shots(lang, text)
            body = markdown.markdown(text, extensions=["attr_list", "md_in_html", "tables", "sane_lists", "fenced_code"])
            out = site / lang / f"{name}.html"
            out.parent.mkdir(parents=True, exist_ok=True)
            text = page(lang, name, meta, body)
            if lang == "fr":
                text = french_spaces(text)
            out.write_text(text, encoding="utf-8")
            print("wrote", out)


if __name__ == "__main__":
    build(Path(sys.argv[1]), Path(sys.argv[2]))
