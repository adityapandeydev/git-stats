# Native CLI reference

[Back to GitStats](../README.md)

Most people don't need the CLI: the GitHub Action (`uses: adityapandeydev/git-stats@main`, set up from Studio) runs it for you. This page is for running the engine yourself.

The engine requires **Zig 0.16.0**. Build from the repository root:

```powershell
zig build -Doptimize=ReleaseFast
```

The executable is `zig-out/bin/git_stats.exe` on Windows and `zig-out/bin/git_stats` on Linux/macOS. Examples below use PowerShell and Windows paths. On other systems, use `./zig-out/bin/git_stats` with the same flags.

## Authentication

Copy [.env.example](../.env.example) to `.env` and set `GH_TOKEN` for local authenticated generation. The token is resolved from `--token`, environment `GH_TOKEN`, environment `GITHUB_TOKEN`, then `.env`. Prefer environment variables or `.env` over command-line secrets. The target username comes from `--username`, `GITHUB_REPOSITORY_OWNER`, or the existing default `adityapandeydev`.

GraphQL contribution metrics require authentication. Public language fetching can use REST without a token. Existing native fallback behavior is retained for compatibility; add `--strict-data` to propagate supported fetch failures and preserve empty activity instead of demonstration fallbacks.

## Generate a card

```powershell
.\zig-out\bin\git_stats.exe --generate --username=YOUR_USERNAME --theme=tokyonight --langs-count=12 --columns=2 --card-width=400 --card-height=294 --svg-icons --strict-data --animate=false --output=generated/languages.svg
.\zig-out\bin\git_stats.exe --streak --username=YOUR_USERNAME --svg-icons --strict-data --animate=false --output=generated/streak.svg
.\zig-out\bin\git_stats.exe --stats --username=YOUR_USERNAME --timeframe=all-time --svg-icons --strict-data --animate=false --output=generated/stats.svg
.\zig-out\bin\git_stats.exe --rhythm --username=YOUR_USERNAME --tz=5.5 --svg-icons --strict-data --animate=false --output=generated/rhythm.svg
.\zig-out\bin\git_stats.exe --radar --username=YOUR_USERNAME --svg-icons --strict-data --animate=false --output=generated/radar.svg
.\zig-out\bin\git_stats.exe --velocity --username=YOUR_USERNAME --svg-icons --strict-data --animate=false --output=generated/velocity.svg
.\zig-out\bin\git_stats.exe --milestones --username=YOUR_USERNAME --card-width=840 --svg-icons --strict-data --animate=false --output=generated/milestones.svg
```

### 2D and 3D cards

Add `--style=3d` or `--style=2d` to any single card. Without it you get the classic card.

```powershell
.\zig-out\bin\git_stats.exe --streak --style=3d --username=YOUR_USERNAME --strict-data --output=generated/streak.svg
.\zig-out\bin\git_stats.exe --generate --style=2d --size=tall --username=YOUR_USERNAME --langs-count=14 --strict-data --output=generated/languages.svg
```

These cards share one grid, so `--size` replaces `--card-width` and `--card-height`:

| Size | File size | Available for |
| --- | --- | --- |
| `standard` | 496 × 316 | Every card |
| `tall` | 496 × 632, exactly two standard cards high | Languages |
| `wide` | 992 × 316, exactly two standard cards across | Streak, rhythm, radar, milestones |

The gap between cards is part of each image, so place images next to each other with no space between the tags. `--theme`, the colour overrides, `--border-radius` (default 14), `--hide-border` and `--animate=false` all apply. `--title`, `--hide-title`, `--layout`, `--columns` and bento grids are classic only.

To show a tall languages card beside two stacked cards, combine them into one image. GitHub adds padding to aligned images, so separate files don't line up. Each argument after the output is a row: one wide card, two normal cards, or two normal cards and a tall one. Put `left:` before a row to move its tall card to the left. 2D and 3D cards can be mixed:

```powershell
node action/compose.mjs generated/profile.svg generated/streak.svg,generated/stats.svg,generated/languages.svg generated/rhythm.svg,generated/velocity.svg
```

### Classic language layouts

Language layout choices are `standard`, `donut`, and `compact`. Use `--hide="HTML,CSS"` to exclude languages (the radar card accepts the same flag) and `--exclude-repo="repo-one,repo-two"` to exclude repositories. Standard languages recalculate displayed percentages after filtering. The two-column minimum height grows with the actual displayed language count; additional height distributes space between rows. Studio's 6–16 language control uses the same renderer.

## Unified bento grids

Unlike Studio's exported individual images, bento mode composes the cards into one SVG:

```powershell
.\zig-out\bin\git_stats.exe --bento --username=YOUR_USERNAME --cards=streak,stats,languages --bento-layout=pillar-right-stack --svg-icons --strict-data --animate=false --output=generated/bento.svg
.\zig-out\bin\git_stats.exe --bento --username=YOUR_USERNAME --cards=streak,stats,rhythm,radar --bento-layout=matrix-2x2 --svg-icons --strict-data --animate=false --output=generated/matrix.svg
.\zig-out\bin\git_stats.exe --bento --username=YOUR_USERNAME --cards=all --bento-layout=master-dashboard --svg-icons --strict-data --animate=false --output=generated/master.svg
.\zig-out\bin\git_stats.exe --bento --username=YOUR_USERNAME --cards=streak,stats,languages --bento-layout=mobile-stack --svg-icons --strict-data --animate=false --output=generated/bento-mobile.svg
```

Embed the desktop/mobile pair only after generating **both** files:

```html
<picture>
  <source media="(max-width: 650px)" srcset="https://raw.githubusercontent.com/YOUR_USERNAME/git-stats/main/generated/bento-mobile.svg" />
  <img src="https://raw.githubusercontent.com/YOUR_USERNAME/git-stats/main/generated/bento.svg" width="100%" alt="GitHub profile statistics" />
</picture>
```

## Options

| Flag | Purpose |
| --- | --- |
| `--generate` | Languages card |
| `--streak`, `--stats`, `--rhythm`, `--radar`, `--velocity`, `--milestones` | Select another standalone card |
| `--bento`, `--grid` | Compose a unified grid |
| `--cards` | Comma-separated grid card IDs, or `all` |
| `--bento-layout` | `auto`, `pillar-right-stack`, `matrix-2x2`, `master-dashboard`, `mobile-stack`, and other native templates |
| `--username` | Target profile |
| `--theme` | Palette name; defaults to `tokyonight` |
| `--style` | `classic` (default), `2d` or `3d` |
| `--size` | `standard`, `tall` or `wide`, for the 2D and 3D styles |
| `--card-width`, `--card-height` | Classic SVG dimensions; standard non-language cards use 424 × 180 |
| `--border-radius` | Outer corner radius, default 4.5 (14 for 2D and 3D); `0` gives square corners |
| `--layout`, `--columns` | Language layout and grid columns |
| `--langs-count` | Language limit, 6–18; default 8 |
| `--hide`, `--exclude-repo` | Comma-separated exclusions for `--generate` and `--radar`; pass the same values to both so the cards agree |
| `--hide-sparkline`, `--show-sparkline=false` | Omit streak momentum |
| `--timeframe` | `all-time` or `this-year`; the latter uses the rolling contribution collection |
| `--tz` | Commit-rhythm UTC offset in hours; default 5.5 |
| `--title` | Custom languages heading |
| `--hide-title`, `--hide-border` | Hide card decorations |
| `--title-color`, `--text-color`, `--bg-color`, `--border-color` | Theme overrides |
| `--animate=false` | Static rendering; animation is enabled by default |
| `--svg-icons` | Lucide SVG paths in place of legacy decorative emoji glyphs |
| `--strict-data` | Opt into explicit failure/empty-data behavior |
| `--output` | Output SVG path; use an explicit path for each card |
| `--token` | Explicit authentication override |

The CLI supports `tokyonight`, `github_dark`, `catppuccin`, `dracula`, `nord`, `synthwave`, `onedark`, `radical`, `midnight`, and `github_light`. Studio exposes eight dark presets and GitHub Light.

The checked-in personal workflow is intentionally separate from Studio's generated workflow. Replacing it with an export adopts the flags and card settings from that export; it does not change the engine's legacy defaults.
