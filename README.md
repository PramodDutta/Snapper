# Snapper

Snapper is a native macOS screenshot editor for QA teams. Capture a bug, link numbered pins to reproduction steps, compare the screenshot with a baseline, and export a Markdown report with a flattened PNG.

**[View a sample bug report](docs/demo/report.md)** · [Releases](https://github.com/PramodDutta/Snapper/releases) · [MIT license](LICENSE)

![Snapper's editor with three numbered steps, a $20 checkout discrepancy, and the corresponding QA report](docs/editor.png)

## Install

Snapper runs on macOS 14 or newer. All features are included in this repository. The app uses SwiftUI, AppKit, Core Graphics, and Vision with no third-party packages, accounts, or cloud services.

### Build on your Mac

With Xcode installed, run these commands in Terminal.

```sh
git clone https://github.com/PramodDutta/Snapper.git
cd Snapper
./build.sh
open dist/Snapper.app
```

The script builds for your Mac's architecture, generates the icon, verifies a local ad hoc signature, and creates `dist/Snapper.zip`. To install, quit Snapper and drag `dist/Snapper.app` into Applications. Launch the installed copy before granting screen recording permission. A rebuild may require a fresh grant.

### Apple silicon build

The [release page](https://github.com/PramodDutta/Snapper/releases/latest) includes an Apple silicon ZIP and its SHA-256 checksum. The app is ad hoc signed and has no Apple notarization. macOS may block the downloaded app. You can build from source using the steps above.

## Try a bug report

1. Open the checkout sample and select **Compare → Try the corrected checkout**. The highlighted pixels show the incorrect total.
2. Select **Report**. Click a step number, then click the screenshot to position its pin. Edit a step in place or choose **Add**. Removing a step renumbers the later pins.
3. Choose **Privacy scan** below the canvas. Enter `headphones` as a custom term to see a matching line covered. Review the image and add manual blackouts with **3**.
4. Choose **Export QA** and a parent folder. Snapper creates a new folder with `report.md` and `evidence.png`. The Markdown references the image by its relative filename. **Copy report** copies the text for a ticket. Attach the PNG separately.

## Capture and edit

Use **Capture** for an area, or use its arrow for a window, the main screen, or a five-second delay. The first capture requires permission in **System Settings → Privacy & Security → Screen & System Audio Recording**. Enable Snapper and relaunch it if macOS asks. The camera menu in the menu bar stays available after you close the editor. Quit with **⌘Q**.

- **Area** — Press **⌃⌥4**, release the keys, then drag a rectangle. Holding Control while releasing the mouse sends the screenshot to the clipboard. In that case, paste with **⌘V**.
- **Window** — Press **⌃⌥5** and click the highlighted window. Snapper omits the window shadow.
- **Cancel** — Press **Esc** during selection to return to the previous image.

You can open, paste, or drop a screenshot without granting capture permission. New images start at their original pixel dimensions. The **Style** tab adds a background, padding, inset, alignment, corner radius, shadow, aspect ratio, exact output size, or watermark. Use **+** to save a reusable style. A custom background photo is saved with the project.

| Action | Shortcut |
| --- | --- |
| Capture area, window, main screen | ⌃⌥4, ⌃⌥5, ⌃⌥3 |
| Open image or project, paste image | ⌘O, ⌘V |
| Select and move, edit a text annotation | V, double-click text |
| Text, arrow, blackout, rectangle | 1, 2, 3, 4 |
| Ellipse | Hold ⌥ while drawing a shape |
| Numbered pin, crop, freehand | 5, 6, 7 |
| Delete selection, cancel tool | Delete, Esc |
| Undo, redo | ⌘Z, ⇧⌘Z |
| Report, Compare, Style | ⌘R, ⌘3, ⌘1 |
| Fit to window, actual size | ⌘0, ⌘2 |
| Copy image, save image, save private project | ⌘C, ⌘S, ⌥⌘S |
| Copy visible text with OCR | ⇧⌘T |
| Export QA evidence | ⇧⌘E |

## Evidence and privacy

- **PNG, JPEG, clipboard, drag, share, and QA exports** flatten the visible image. JPEG uses white behind transparent regions. Drag **Drag PNG** from the status bar to Finder. Double-click outside the image to copy and close.
- **Editable `.snapper` projects include unredacted pixels**, annotations, privacy settings, and report text. Keep these files private. Save a project before leaving if you need to edit it again.
- Apple Vision processes text on the Mac. Detection can miss text and covers whole matching lines. Check the image manually. Write report notes without sensitive information. The image scanner does not edit your notes.
- **Compare** uses the current source after cropping, before annotation or styling. Pick an equal-sized baseline. A pixel counts as changed if any 8-bit sRGB color or alpha channel differs by more than the tolerance. The report includes the count and percentage. The pink overlay is exported only when enabled. The baseline remains in memory for this session.
- Inputs are limited to 48 megapixels, comparisons to 32 megapixels, and outputs to 64 megapixels. An edge can be up to 32,768 pixels.

## Tests and contributions

Run the regular suite with `swift test`. It uses synthetic images and skips the live capture check. To include that check, run the following command on a Mac with an unlocked desktop.

```sh
SNAPPER_LIVE_TEST=1 swift test
```

The live test briefly shows a test window, captures it and a rectangle inside it using macOS, checks both PNG exports, and deletes the temporary images. Keep the test window unobstructed. The test host may need screen recording permission. The manual crosshair and window picker checks are described in [Contributing](CONTRIBUTING.md).

Bug reports and pull requests are welcome. Use the sample checkout or synthetic data when posting public issues.

## License

Snapper is available under the [MIT license](LICENSE).
