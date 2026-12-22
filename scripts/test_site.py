"""Checks the landing page (site/public) against what it copies from the app: theme colours, stroke
order, lesson counts and the iOS version. Also that every page works under the CSP in _headers and
that the fonts, which hold only the characters the pages use, have them all."""

import json
import re
import unittest
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site" / "public"
PAGES = ("index.html", "privacy.html", "404.html")

BOOK_COVER = ROOT / "Packages/VerbKit/Sources/VerbKit/Seal/BookCover.swift"
PALETTES = ROOT / "App/Theme/ThemePalettes.swift"
PALETTE_CHOICE = ROOT / "App/Theme/ThemePalette.swift"


def read(path):
    return path.read_text(encoding="utf-8")


def page_data(name):
    return json.loads(read(ROOT / "data" / f"{name}.json"))[name]


def contrast(a, b):
    def luminance(colour):
        channels = [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
        r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b

    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


class Tags(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.found = []
        self.feed(html)

    def handle_starttag(self, tag, attrs):
        self.found.append((tag, dict(attrs)))


class ThemeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        rules = re.findall(r'\[data-theme="(\w+)"\] \{(.*?)\}', read(SITE / "themes.css"), re.S)
        cls.themes = {name: dict(re.findall(r"--([\w-]+): (#\w{6})", body)) for name, body in rules}

    def test_covers_match_the_app_icon(self):
        faces = re.findall(
            r"case \(\.(\w+), false\): day\(cover: 0x(\w{6}), thread: 0x(\w{6}), paper: 0x(\w{6}), "
            r"ink: 0x(\w{6}), mark: 0x(\w{6})\)", read(BOOK_COVER))
        self.assertEqual({face[0] for face in faces}, set(self.themes))
        for name, *colours in faces:
            with self.subTest(theme=name):
                theme = self.themes[name]
                ours = [theme[key] for key in ("icon-cloth", "thread", "slip", "sink", "icon-mark")]
                self.assertEqual(ours, [f"#{c}" for c in colours])

    def test_pages_match_the_app_palettes(self):
        light = dict(re.findall(r"case \.(\w+): isDark \? \.\w+ : \.(\w+)", read(PALETTE_CHOICE)))
        palettes = dict(re.findall(r"static let (\w+) = ThemePalette\((.*?)\)", read(PALETTES), re.S))
        self.assertEqual(set(light), set(self.themes))
        for name, palette in light.items():
            with self.subTest(theme=name):
                keys = ("paper", "card", "ink", "muted", "rule", "mark")  # the initialiser's order
                ours = [self.themes[name][key] for key in keys]
                values = re.findall(r"0x(\w{6})", palettes[palette])
                self.assertEqual(ours, [f"#{v}" for v in values[:len(keys)]])

    def test_text_is_readable_on_every_cover(self):
        for name, theme in self.themes.items():
            with self.subTest(theme=name):
                self.assertGreaterEqual(contrast(theme["cloth"], theme["slip"]), 4.5)
                self.assertGreaterEqual(contrast(theme["paper"], theme["ink"]), 4.5)
                self.assertGreaterEqual(contrast(theme["card"], theme["ink"]), 4.5)

    def test_every_theme_can_be_chosen(self):
        chosen = re.findall(r'class="cover-choice" data-theme="(\w+)"', read(SITE / "index.html"))
        self.assertEqual(sorted(chosen), sorted(self.themes))


class ContentTests(unittest.TestCase):
    def test_counts_are_not_more_than_the_app_has(self):
        # Adding data must not break the page, so it may say less than there is, never more.
        html = read(SITE / "index.html")
        claims = {"verbs": r"(\d[\d,]*) (?:everyday )?verbs", "grammar": r"(\d[\d,]*) (?:grammar )?lessons",
                  "counters": r"(\d[\d,]*) (?:counters|ways to count)", "kanji": r"(\d[\d,]*) everyday kanji"}
        for name, pattern in claims.items():
            with self.subTest(data=name):
                counts = [int(n.replace(",", "")) for n in re.findall(pattern, html)]
                self.assertTrue(counts)
                self.assertLessEqual(max(counts), len(page_data(name)))

    def test_strokes_match_the_kanji_data(self):
        strokes = re.findall(r'<path pathLength="1" d="([^"]+)"(?: class="drawn")?/>',
                             read(SITE / "index.html").split('id="strokes"')[1].split("</svg>")[0])
        self.assertEqual(strokes, page_data("kanji")["箱"]["strokes"])

    def test_ios_version_matches_the_project(self):
        version = re.search(r'iOS: "?(\d+)', read(ROOT / "project.yml"))[1]
        self.assertIn(f"iOS {version} or later", read(SITE / "index.html"))

    def test_data_credits_stay(self):
        html = read(SITE / "index.html")
        for credit in ("Ulrich Apel", "by-sa/3.0", "EDRDG", "by-sa/4.0"):
            self.assertIn(credit, html)


class PageTests(unittest.TestCase):
    def test_nothing_inline_that_the_csp_blocks(self):
        for page in PAGES:
            for tag, attrs in Tags(read(SITE / page)).found:
                with self.subTest(page=page, tag=tag):
                    self.assertNotEqual(tag, "style")
                    self.assertNotIn("style", attrs)
                    self.assertFalse([a for a in attrs if a.startswith("on")])
                    if tag == "script":
                        self.assertIn("src", attrs)

    def test_local_links_and_files_exist(self):
        for page in PAGES:
            tags = Tags(read(SITE / page)).found
            ids = {attrs["id"] for _, attrs in tags if "id" in attrs}
            for tag, attrs in tags:
                target = attrs.get("href") or attrs.get("src") or attrs.get("content", "")
                target = target.removeprefix("https://kotobako.app")
                with self.subTest(page=page, target=target):
                    if target.startswith("#"):
                        self.assertIn(target[1:], ids)
                    elif target.startswith("/"):
                        file = SITE / (target[1:] or "index.html")
                        self.assertTrue(file.is_file() or file.with_suffix(".html").is_file())
        for url in re.findall(r'url\("/([^"]+)"\)', read(SITE / "styles.css")):
            self.assertTrue((SITE / url).is_file(), url)

    def test_fonts_have_every_japanese_character(self):
        used = {c for page in PAGES for c in read(SITE / page) if ord(c) >= 0x2E80}
        subset = set(read(ROOT / "site" / "font-characters.txt").strip())
        self.assertEqual(used, subset, "rebuild the fonts: see site/README.md")


if __name__ == "__main__":
    unittest.main()
