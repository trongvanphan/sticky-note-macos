# Verification

What has to pass for a change, by the paths it touches. Report results as they are; say what was not run.

| Changed | Run |
|---|---|
| Any Swift file | `scripts/test.sh` |
| `Sources/StickyApp/**`, `Resources/**` | also `scripts/build-app.sh`, then look at `scripts/render.sh` output |
| Launch, store, windows, text drawing | also `scripts/measure.sh` |
| Menus, focus, dragging, panels, the Library | also `scripts/ui-test.sh`, when nobody uses the Mac; a new feature a person clicks gets steps in it |
| `scripts/**`, `.github/**` | the script itself, and `bash -n` |
| `windows/**`, `Tests/Samples/**` | in `windows/`: `cargo fmt --check` and, once `sticky-core` exists, `cargo test -p sticky-core` and `cargo clippy -p sticky-core -- -D warnings`. `sticky-platform` and `sticky-app` are built and tested only by the Windows workflow (`docs/factory/README.md` § Work that only CI can build). For samples also `scripts/test.sh` |
| `context/**`, `docs/**` only | links and names mentioned still exist |

`scripts/check.sh` runs the tests, the release build and the budgets in one go. CI runs tests and the app build.

`scripts/render.sh` draws sample notes and windows to `dist/render/*.png` without showing a window and without any
permission. Open the pictures: a green test does not mean it looks right.
