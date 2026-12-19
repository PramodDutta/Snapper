# Contributing to Snapper

Use macOS 14 or newer with Xcode and its command line tools. Open `Package.swift` in Xcode or work in Terminal. Snapper has no third-party packages.

## Make a change

1. Reproduce the issue with the built-in checkout or another synthetic image.
2. Add a regression test in `Tests/SnapperTests` when possible. Run `swift test` and `./build.sh`.
3. If your change affects capture, run `SNAPPER_LIVE_TEST=1 swift test` on an unlocked desktop. Keep the temporary window unobstructed.
4. Describe the observed and expected behavior, macOS version, Mac architecture, and test results in the pull request.

Review any images and report text before posting an issue. Public examples should use synthetic data. Editable projects can contain the original screenshot even after redaction.

## Verify interactive capture

Start the built app with `open dist/Snapper.app`. Quit other copies first so they don't compete for the global shortcuts. Use a window with sample content.

| Check | Expected result |
| --- | --- |
| Press ⌃⌥4, release all keys, and drag a rectangle | Snapper hides and returns with only the selected area. The status bar shows its pixel dimensions. |
| Start another capture and press Esc | The existing screenshot and its dimensions stay unchanged. |
| Press ⌃⌥5 and click the sample window | The highlighted window opens in the editor without its drop shadow. |
| Choose the main screen, then the five-second delay | Each produces a fresh main-display image without the editor. |
| Add a step pin, cover a test email, and export QA | The report links to the PNG, the pin matches the step, and the email is covered. |
| Save a private project and reopen it | The original image, editable annotations, and report fields are restored. |

The opt-in live test uses a fixed rectangle and window ID with the macOS screenshot utility. It checks that the region matches the same pixels of the window and both survive the editor's PNG export. The interactive checks cover the mouse and keyboard paths separately.

## Regenerate the demo

The documentation images come from the app's synthetic checkout and an offscreen render of its editor. From the repository root, run the following commands. They replace the demo files in `docs/`.

```sh
mkdir -p .build
xcrun swiftc -parse-as-library -o .build/preview-docs Tools/Preview.swift Sources/Snapper/[A-Z]*.swift
.build/preview-docs
```

The image scale and fonts may vary by display and macOS version. To see the sample data or change the order totals, open [Example.swift](Sources/Snapper/Example.swift).
