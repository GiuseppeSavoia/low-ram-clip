# Low RAM Clip

**A clipboard history manager for macOS that uses ~20 MB of RAM.**

Most clipboard managers keep every copied image decoded in memory and pull in heavy UI frameworks. On a 16 GB Mac, a popular one was using **800+ MB**. Low RAM Clip does the same job in **~11–20 MB**, with text *and* images.

| | RAM at idle |
|---|---|
| Typical clipboard manager (with image history) | ~800 MB |
| **Low RAM Clip** (50 texts + 20 images) | **~11–20 MB** |
| Low RAM Clip with the menu open | ~18 MB |

## Features

- 📋 Text history: last 50 entries, consecutive duplicates skipped
- 🖼️ Image history: last 20 images (max 200 MB on disk), duplicates skipped by hash
- ⌨️ Global hotkey **⌘⇧V** opens the history at the cursor
- 🔒 Ignores content marked as concealed/transient (password managers)
- 🧹 "Clear history" also deletes saved images
- 🪶 Menu bar only, no Dock icon, zero dependencies, ~270 lines of Swift

## How it stays light

- **Pure AppKit** (`NSStatusItem` + `NSMenu`): no SwiftUI, no SwiftData, no web views.
- **Images live on disk, not in RAM.** Each copied image is written as a PNG to `~/Library/Application Support/MiniClip/images/`; memory holds only the file path.
- **Thumbnails on demand.** 32 px previews are generated with `CGImageSourceCreateThumbnailAtIndex` (no full decode) when the menu opens, and released when it closes.
- **Cheap polling.** It checks `NSPasteboard.changeCount` every 0.5 s, which is just an integer comparison.

## Download

Prefer not to build it? Download `MiniClip.zip` from the [latest release](https://github.com/GiuseppeSavoia/low-ram-clip/releases/latest), unzip it and move `MiniClip.app` to Applications.

The app is not notarized by Apple, so the first time macOS blocks it: open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. Building from source (below) avoids this.

## Install

Requires macOS 13+ on Apple Silicon and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/GiuseppeSavoia/low-ram-clip.git
cd low-ram-clip
./build.sh
open build/MiniClip.app
```

To start it at login: System Settings → General → Login Items → add `MiniClip.app`.

## Usage

- Copy as usual. Press **⌘⇧V** (or click the menu bar icon) to see the history.
- Pick an entry: it goes back to the clipboard, ready to paste with ⌘V.

## Limitations

- Polling every 0.5 s means that if you copy several things within half a second, one may be missed.
- Text over 10 KB is not stored.
- The build script targets `arm64`; change `-target` in `build.sh` for Intel Macs.

## See also

- [Low RAM Monitor](https://github.com/GiuseppeSavoia/low-ram-monitor) · [Low RAM Awake](https://github.com/GiuseppeSavoia/low-ram-awake) · [Low RAM Note](https://github.com/GiuseppeSavoia/low-ram-note) · [Low RAM X](https://github.com/GiuseppeSavoia/low-ram-x)

## License

MIT
