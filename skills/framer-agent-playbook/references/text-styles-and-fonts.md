# Text styles and fonts

- **Merging text styles: create the target, re-point every layer, then delete.** Re-pointing a
  layer with `SET <id> textStylePreset="<new>"` keeps its inline colours on the root and on each
  run, and breakpoint replicas follow the primary. Component variant overrides do not: serialize
  every layer that used the old style (primaries, replicas, variants), read back which still name
  it and `SET` those too. Where the old and new styles differ in colour, compare each run's
  effective colour before and after on every copy, variants included: a colour fixed on the
  primary flows into a variant that already had the right colour from its own style. Rename by
  the same route; renaming a style in place orphans its references (2026-10-05).
- **Moving an inline-styled layer onto a text style drops its inline colour.** On a text layer with
  no style (font, size and colour set inline), `SET <id> textStylePreset="<style>"` replaced every
  inline attribute, colour included: the layer took the style's own `textColor`, on every
  breakpoint. Re-pointing from one style to another keeps colours (above); this case does not.
  Read `textColor` before the switch and `SET` it again after: inline `textColor` is accepted next
  to a style, and the breakpoint copies follow (2026-10-21).
- **`getNodesOfTypes({types:["TextStylePresetNode"]})` also returns two breakpoint copies of every
  style**, named without the folder and carrying `$originalId`. Count and delete only entries
  without `$originalId`; copies whose original is gone can be deleted the same way.
- **`readComponentControls` keeps a new component's variant names from creation** ("Variant 2")
  after `SET name` renames them. Instances still resolve `$control__variant="<new name>"`; check
  the published page rather than the controls list.

- **Text style presets are referenced by full path, colour styles by id.** Through the
  `@framer/agent` CLI a node stores `textStylePreset="Display/XL"`, so putting a slash in a text
  preset's name renames it and orphans every reference. Colour styles are `var(--token-<id>)` and
  reorganise freely. Component names take folders safely too, because instances reference
  `canvasComponent/<id>:default`. Through the Framer connector, layers hold the style's id, and
  the Assets panel files styles into folders without renaming them: see
  [`assets-panel.md`](assets-panel.md) (2026-10-30).
- **Wrap on a text style reaches every layer that uses it, auto-width ones included.** Setting
  `textWrap: "pretty"` on a body style shrank two auto-width button labels that used it from 217 px
  to 122 px, and the buttons overlapped. Set Balance or Pretty per layer, or only on a style that
  no auto-width text uses, and compare layer sizes before and after (2026-10-30).
- **Link, inline code, blockquote and table presets can be renamed into folders.** `SET <id>
  name="Links/Nav"` on a `LinkStylePresetNode` (and the same on the other three types) carried every
  layer's `linkStylePreset`, `inlineCodeStylePreset`, `blockquoteStylePreset` and
  `tableStylePreset` to the new name, 155 references on one site, with no re-pointing (2026-10-16).
- **A preset blocks inline type.** `+RichTextNode … textStylePreset="X" fontSize="14px"` (or
  `fontWeight`) errors with "Inline styles are ignored while a text style preset is set". Inline
  `textColor` and `textAlignment` are accepted, so colour overrides on dark sections need no extra
  preset. To override type per node through the CLI, detach first with `SET id
  textStylePreset="null";`, then a **second** `SET` with the inline styles. Through the connector,
  `tree.patch(id, { textStylePreset: null, fontSize: "40px" })` does both in one patch, and removing
  the preset copies its styles onto the node (2026-12-09).
- **Auto-fit type (`fontSize="auto-fit(100%)"`) refuses a text style preset**, on the node and next
  to one. A wordmark that must fill its width is a component holding one inline-styled text layer,
  so its font still changes in one place (2026-10-15).
- **Auto-fit text publishes as an SVG whose `viewBox` Framer measures once, when Fit is set**, at
  the node's base font size, with the height rounded to whole pixels. The text sits in a
  `foreignObject` of that box. Chrome paints glyphs past it and Safari clips them: at line height
  0.7em, Safari cut the top and bottom off a round capital S. A later `lineHeight` or font change
  does not re-measure the box. Give auto-fit text line height `1em`, and after changing its font or
  line height, set the size to a number and back to Fit. Without WebKit, check the clip in
  Chromium: hide everything but the SVG, screenshot it at 2x, and compare the rows that hold
  ink with the SVG's box (2026-10-15).
- **The agent can refuse auto-fit without saying so.** From midday on 2026-10-15,
  `fontSize="auto-fit(100%)"` returned no error and left a px size, on `SET` and on `+RichTextNode`,
  on any text node and font, from the CLI and from exec, in new sessions, for hours. Read `fontSize`
  back after setting it; if it is still px, ask the user to pick Fit in the editor (2026-10-15).
- **A text style with Pretty wrap (`textWrap` "pretty") publishes an auto-width label at its
  min-content width**, so a row of one-line links overlapped. Turn Pretty wrap off on styles used
  for short labels (2026-10-15).
- **Preset breakpoint slots do not map to fixed widths. Read `minWidth` back after writing.** Two
  projects gave opposite orders:
  - One project (2026-08-21, presets that existed before tablet and phone were added):
    `default` was the narrowest slot (`minWidth: 0`), then `small` (810), then `medium` (1200).
    Setting `minWidth` yourself errored ("Cannot set a positive `minWidth` on the last/narrowest
    breakpoint slot"); writing the slots in two calls (`default` + `medium`, then `small`) let
    Framer assign them.
  - Another (2026-09-22, presets created on a single-breakpoint page): `default` was desktop
    (`minWidth: 1200px`, not settable), `medium` 810px, `small` 0px, and a `large` slot was rejected.
    One `SET` with all three slots worked.

  So: write the sizes, `serialize` the preset with `attributeFilter: ["breakpoint"]`, and check that
  the biggest `fontSize` sits on the biggest `minWidth` before styling anything else.
- **`letterSpacing` on a preset takes px or rem only**, while `breakpoint.<label>.letterSpacing`
  accepts em.
- **A failed `text=` binding drops the node's preset** (it falls back to Inter 16 black). So does a
  plain `SET <id> text="…"` on an existing preset-bound node. Re-apply `textStylePreset` in the same
  or the next `SET`.
- **`ControlType.Font` ignores `fontWeight` in `defaultValue` and rewrites unknown families.** It
  always hands back `fontWeight: 400`, and a `fontFamily` it does not recognise becomes Inter. Size,
  letter-spacing and line-height stick. Font control values set through the DSL are stored but do not
  render until the control is touched in the UI, so make the component's own defaults match the
  intended families.
- **Code-component colour controls do not resolve `var(--token-…)` strings.** Pass literal hex to
  `$control__` colour props of code components.
- **Text presets carry OpenType features by default** (`blwf`, `cv03`, `cv04`, `cv09`, `cv11`).
  On Mona Sans, `tnum` draws a dotted zero; set it `off` on presets that show prices or counts (2026-09-27).
- **A hover underline under a preset needs its own preset.** Inline `textDecoration` is rejected on
  a preset-bound node, so make "Title" and "Title Hover" presets and swap them between variants (2026-09-27).
- **Link presets need `link.textColor`**, or linked text renders browser blue on the live site (2026-09-27).
- **A `fontName` change can report "applied cleanly" and not stick.** Switching a node from Times
  New Roman to Libre Caslon Display left the old family in place; the same `SET` with
  `fontWeight="400"` added went through. Read `fontName` back after every family change (2026-10-14).

## Check a font's variation axes before designing around them

Framer's copy of a Google font does **not** always carry the same variation axes as the version on
Google Fonts. Verified 2026-08-01: **Framer's `Archivo` exposes only `wght` (100–900), no `wdth`**,
even though Google's Archivo has a width axis. A design built on wide Archivo renders silently at
default width in Framer; nothing errors, it just comes out narrow.

Check first. Through the connector, `await api.fonts.get("Archivo")` returns the family's weights,
styles, variation axes and OpenType features, or `null`; `api.fonts.list()` returns the catalog to
filter in the program. Through the CLI, use `font-search` with `name`:

```js
await framer.agent.readProject([{ type: "font-search", name: "Archivo" }], { pagePath: "/" })
// → { name, weights, styles, category, variationAxes: [{tag,minValue,maxValue,defaultValue}], openTypeFeatures }
```

The next two bullets were found through the CLI's `font-search`.

- **`{ query: "..." }` returns `[]` for a bare family name**, including fonts that definitely
  exist. An empty result is not proof of absence. `name` also returns `[]` for
  a family that is already in `<project-fonts>` (Mona Sans did), and for workspace custom
  fonts (Departure Mono did).
- **Workspace custom fonts are listed in `<custom-fonts>`** in the agent's context. Copy the family
  string exactly; casing matters, and a lower-case family name stays lower case. An upload is
  workspace-scoped, so every project in the workspace can use it. The list can lag a fresh upload: then have the user apply
  the font once through the editor's font picker and read `fontName` back off that node. A guessed
  name falls back to a look-alike without an error, so confirm with a screenshot (2026-07-31).
- Families with a usable `wdth` above 100 (as of 2026-08-01): Mona Sans and Hubot Sans (75–125),
  Georama (62.5–150), Saira (50–125), Science Gothic (50–200), Google Sans Flex and Roboto Flex
  (25–151). `Archivo Narrow` and `Archivo Black` are separate families, not axis positions.

Through the CLI, `framer.getFonts()` returns all ~9,500 individual cuts with a `selector` like `GF;Mona Sans-700`
(`GF` = Google Fonts, `FS` = Framer's own). It confirms a family exists and which cuts ship, but it
does **not** report variation axes. Only `font-search` does.

- **Text style presets start with `paragraphSpacing` 20.** A multi-line ASCII logo or file tree
  shows gaps between lines until the preset gets `paragraphSpacing="0"` (2026-10-08).
- **`openTypeFontFeatures.*` on a node that has a text style fails the whole `+RichTextNode`.**
  Put the feature on the preset or drop it (2026-10-08).
