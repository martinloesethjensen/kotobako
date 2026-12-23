# kotobako.app

The landing page: a book that has lost its name, four riddles that give it back, and the app's features
inside the opened book. Plain HTML, CSS and JavaScript in `public/`, with no build step and no
dependencies. **It is not deployed yet.**

```sh
python3 -m http.server --directory site/public   # then open http://localhost:8000
make site-test                                   # what CI runs
```

| File | What it is |
|---|---|
| `public/index.html` | The page and all its words, including the reply to each answer (`data-reply`) |
| `public/riddle.js` | Plays the riddles, turns the book's pages, changes the cover |
| `public/styles.css` | Layout and motion. Everything stops moving under Reduce Motion |
| `public/themes.css` | The app's ten themes, copied from `BookCover.swift` and `ThemePalettes.swift` |
| `public/privacy.html` | The privacy policy, blank until release |
| `public/404.html` | Cloudflare Pages serves it for unknown addresses |
| `public/_headers` | Cloudflare Pages headers. The CSP allows nothing inline and nothing from other hosts |
| `font-characters.txt` | The Japanese characters in the fonts |

`scripts/test_site.py` fails if the page drifts from the app: theme colours, the strokes of 箱, the
iOS version, or a count higher than the data has.

## Fonts

Shippori Mincho 600 and Zen Kaku Gothic New 400 and 700, both under the SIL Open Font License (next to
the files). The Japanese files hold only the characters the pages use, so new Japanese text needs new
files. Put every Japanese character the pages use in `font-characters.txt`, then for each font take the full
Japanese file from `@fontsource/shippori-mincho` or `@fontsource/zen-kaku-gothic-new` on npm and run:

```sh
pip install fonttools brotli
pyftsubset <full font>.woff2 --text-file=site/font-characters.txt --layout-features='*' \
  --flavor=woff2 --output-file=site/public/fonts/<name>-japanese.woff2
```

## Before it goes live

Create a Cloudflare Pages project for it: no build command, output directory `site/public`, and build
watch path `site/public/*`.

## Before the app is released

- Replace the `[CONTACT EMAIL]` placeholder in `index.html`.
- Write the privacy policy and remove `noindex` from `privacy.html`.
