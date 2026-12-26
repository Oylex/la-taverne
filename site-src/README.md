# Web guide

The source of the player guide at https://lataverne.oylex.com, in French and English. The pages in
`site/fr/` and `site/en/` are generated from here: change the text here, never there.

- `content/fr/`, `content/en/`: the text, one Markdown file per page. A change goes in both languages.
- `build.py`: the generator, with the menu, the footer, the links and the version number.
- In `site/`, written by hand: `css/`, `js/`, `index.html`, `404.html`, and the pictures in `img/`.

## Build

```
pip install markdown pillow
python site-src/build.py site-src/content site
```

Then open `site/fr/index.html` and `site/en/index.html` in a browser, also in a narrow window
(phone), and commit the source and the pages together.

## Writing

- Short, for players. Buttons and tabs are named exactly as in the game (French: `LaTaverne/Locale.lua`).
- French: type normal spaces before : ; ! ?, the generator makes them non-breaking.
- Links between pages use the section ids (`{#planned}`), the same in both languages.
- A picture: `!shot name | caption | description for screen readers` (`!shot-small` for a small one),
  from `site/img/fr/name.webp`. One French set for both languages, taken in demo mode
  (`/taverne demo`): no real player's name. A picture that isn't there yet shows as "Screenshot coming".
- The version number (`VERSION` in `build.py`) and the "What's new" page change at a release only.
