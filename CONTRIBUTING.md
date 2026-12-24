# Contributing to GitStats

Thanks for helping. Small, focused pull requests are the easiest to review. For a new card or a larger change, open an issue first so we can agree on the design.

## Set up

You need **Zig 0.16.0** and **Node 24**. No GitHub token is needed: Studio and the tests use a made-up sample developer.

```sh
cd frontend
npm ci
npm run engine   # builds the renderers for the browser
npm run dev      # opens Studio
```

## Add a theme

A theme is a set of colours, written in two places:

1. `src/renderer/themes.zig`: copy an existing theme, change its `name`, `label` and colours, and add it to `getTheme`.
2. `frontend/src/constants/themes.js`: add the same colours so Studio can show the swatch.

`npm test` fails if the two don't match. The 2D and 3D cards adjust colours for contrast by themselves, so check your theme in Studio in 3D, 2D and Classic.

## Change or add a card

| Style | File |
| --- | --- |
| 2D and 3D | `src/renderer/sculpt.zig` |
| Classic | one file per card in `src/renderer/` |

Rules the 2D and 3D cards follow:

- Nothing is drawn outside the frame.
- A standard card is 496 × 316. Tall is exactly two of them high, wide is exactly two across. That is what lets any cards line up.
- Every `id`, class and animation name starts with the card's own prefix, because three cards can share one image.
- Text shrinks to fit. Try long names, zeros and very large numbers.
- No scripts, web fonts or external images. GitHub blocks them.

## Before you open a pull request

```sh
zig build test
cd frontend
npm run engine
npm run lint
npm test
npm run test:parity   # native and browser cards must be identical
npm run previews      # only if a card's look changed
```

Never commit a token or your own profile's data. Files in `generated/` belong to the project owner's profile and are written by a workflow, so leave them out of your change.
