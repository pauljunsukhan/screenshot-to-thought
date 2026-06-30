# Visual Validation Loop

`script/validate_visual_layout.sh` is the lightweight closed-loop check for macOS UI layout polish. It builds the app, launches the signed bundle, finds the real app window with CoreGraphics, captures that window by id, and stores screenshots plus metrics in `.devspace/validation`.

Run it from the repo root:

```bash
script/validate_visual_layout.sh
```

Useful options:

```bash
script/validate_visual_layout.sh --skip-build
script/validate_visual_layout.sh --skip-dark
script/validate_visual_layout.sh --keep-running
script/validate_visual_layout.sh --output-dir .devspace/validation/manual-check
```

Artifacts are intentionally ignored by git because `.devspace/` is ignored. Each run writes:

- `summary.txt`: app bundle, thresholds, window owner/id/bounds, and artifact paths.
- `windows-system.tsv` / `windows-dark.tsv`: the visible macOS window list used for selection.
- `system.png`: the captured app window in the current/system appearance.
- `dark.png`: the captured app window after a per-app dark appearance override.
- `*.metrics.json`: deterministic image metrics and check results.

## Checks

The script fails with useful error text for:

- build or launch failure from `script/build_and_run.sh --verify`
- missing app process or missing on-screen app window
- `screencapture -l <window-id>` failure or empty capture
- a window smaller than the expected app minimum
- a top content inset above the forehead threshold
- no vertical split detected in the expected native sidebar band
- dark capture chrome that is still too bright

The sidebar check is intentionally image-based rather than accessibility-based, so it does not require Accessibility permission. It looks for a stable vertical edge in the expected `NavigationSplitView` sidebar range. If a future UI intentionally changes the sidebar width, prefer adjusting `SCREENSHOT_TO_THOUGHT_SIDEBAR_MIN_SCORE` or the script scan band in the same branch as that UI change, and include before/after captures in `.devspace/validation`.

## Dark Mode

The dark path relaunches the app with:

```bash
open -n "dist/Screenshot to Thought.app" --args --visual-validation-dark-mode
```

The hidden launch argument sets `NSApp.appearance` to `.darkAqua` for that process only. It keeps dark-mode validation local to the launched app instance and avoids changing the user's global macOS appearance.

## Sidebar Preservation

The app should keep using the native `NavigationSplitView` sidebar. The automated check verifies the captured window still has a stable sidebar split, which catches the common regression where layout work turns the app into a single wide custom stack or introduces a large blank top forehead. If future work intentionally changes the native sidebar width or toggle behavior, keep the visual artifacts from before and after the change and update the threshold in the same branch.

## Thresholds

Thresholds can be tuned without editing the script:

```bash
SCREENSHOT_TO_THOUGHT_FOREHEAD_LIMIT=72 \
SCREENSHOT_TO_THOUGHT_SIDEBAR_MIN_SCORE=0.004 \
SCREENSHOT_TO_THOUGHT_DARK_MAX_LUMA=0.48 \
script/validate_visual_layout.sh
```

Treat threshold changes as layout-contract changes. The normal polish loop is:

1. Run the script on the current baseline.
2. Make the UI change.
3. Run the script again.
4. Compare `summary.txt`, the PNG captures, and `*.metrics.json`.
