<div align="center">
    <img src="Ice/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width=200 height=200>
    <h1>Ice Ultra Lite</h1>
    <p>An ultra-light menu bar manager for macOS, rebuilt in pure AppKit.</p>
</div>

![Platform](https://img.shields.io/badge/platform-macOS-blue?style=flat-square)
![Requirements](https://img.shields.io/badge/requirements-macOS%2014%2B-fa4e49?style=flat-square)
[![License](https://img.shields.io/badge/license-GPL--3.0-lightgrey?style=flat-square)](LICENSE)
[![Release](https://img.shields.io/badge/release-v0.11.12-blue?style=flat-square)](https://github.com/ookam147/Ice-Ultra-Lite/releases/latest)

Ice Ultra Lite is a minimal build of [Ice](https://github.com/jordanbaird/Ice) that keeps the menu bar features people actually use every day, and nothing else. It has no settings window, no hotkeys, no automatic updates and no third-party dependencies, so it idles at about **12 MB** of memory on 3 threads with **zero idle wakeups**.

> [!NOTE]
> This is an unofficial fork aimed at people who want the smallest possible footprint. For the full feature set (customizable appearance, hotkeys, the Ice Bar, automatic updates), use upstream Ice.

## What it does

- **Hide and show menu bar items.** Click the chevron to collapse everything to its left.
- **Arrange items.** Hold ⌘ and drag an item to reveal all sections, then drop it where you want it.
- **Search menu bar items.** Right-click the Ice icon or empty menu bar space and choose *Search Menu Bar Items*. Selecting a result shows the item and opens it, then hides it again after 15 seconds.
- **Launch at login**, toggled from the right-click menu.

There is no configuration UI. The build is fixed to the behavior above: one hidden section, a chevron as the Ice icon, no section dividers, no hover, click or scroll to show. To change any of that, edit `Ice/Main/Configuration.swift` and rebuild.

### Not included

These upstream features were removed rather than switched off, so none of their code ships in the binary: the settings window, menu bar appearance customization, the Ice Bar, hotkeys, the always-hidden section, automatic rehide, menu bar item spacing, automatic updates and the permissions and migration flows.

## Why it is small

| | Earlier AppKit build of this fork | Ice Ultra Lite |
| --- | --- | --- |
| Memory right after launch | about 22 MB | about 12 MB |
| Memory after long-running use | about 70 MB after several weeks | stays in the 15–20 MB range in testing |
| Threads while idle | 5 | 3 |
| Wakeups while idle | about 12 per second | 0 |
| Executable | about 2.2 MB | 340 KB |
| Third-party code | Sparkle, AXSwift, SwiftUI, Combine | none |

The comparison is against the previous build of this fork, which still bundled Sparkle, AXSwift and SwiftUI. Measurements were taken on one machine (Apple Silicon, macOS 15) with the same menu bar items in both builds, so treat them as indicative rather than exact. The long-running figure is the one measurement not yet repeated for Ice Ultra Lite, which has not been running for weeks.

The design is documented in [docs/ULTRA_LITE.md](docs/ULTRA_LITE.md). In short:

- **Nothing runs while idle.** There are no timers, no caches and no mouse or scroll monitoring. The app wakes up for right-clicks and ⌘-drags only, and menu bar items are read only while search is open.
- **Search runs in its own process.** Text input, app icons and window drawing load a lot of system frameworks. The search panel runs in a short-lived child process that quits as soon as the panel closes, which returns all of that memory to the system.
- **No dead code.** Features this build does not have are deleted at the source level.

After the first use, memory settles around 15–20 MB rather than 12 MB. The difference is system frameworks that macOS loads the first time a menu or a window is drawn, and that no app can unload.

## Install

Requirements: macOS 14 or later, Apple Silicon.

### Build it yourself

You need Xcode or the Command Line Tools. No other dependencies.

```sh
python3 Scripts/build-native.py
```

The script builds `build/UltraLite/Ice Ultra Lite.app` and a zip next to it, without installing or launching anything. Move the app to your `Applications` folder.

By default the app is ad-hoc signed, which macOS treats as a new app after every rebuild, so you have to grant Accessibility again. To keep the permission across rebuilds, sign with a stable identity:

```sh
ICE_SIGN_IDENTITY="Apple Development: your@email.com (TEAMID)" python3 Scripts/build-native.py
```

### First launch

**Right-click the app and choose Open**, then click **Open** in the dialog. This is only needed once: macOS checks every app downloaded from the internet, and this build is not notarized by Apple.

If the dialog only offers "Move to Trash", run this once in Terminal instead:

```sh
xattr -dr com.apple.quarantine "/Applications/Ice Ultra Lite.app"
```

### Grant Accessibility

Ice needs the Accessibility permission to read and click menu bar items. It asks for it at launch, or you can add *Ice Ultra Lite* under **System Settings → Privacy & Security → Accessibility**.

### Coming from Ice

Ice Ultra Lite uses the same bundle identifier and the same status item positions as Ice, so your existing arrangement carries over. Quit Ice before launching Ice Ultra Lite, since two instances would compete for the same status items. If Ice was set to launch at login, turn *Launch at Login* off and on again from the Ice Ultra Lite menu so the login item points at the new app.

## Development

```sh
# Type-check every source file
xcrun swiftc -typecheck -parse-as-library -module-name Ice -swift-version 5 \
  -target arm64-apple-macosx14.0 $(find Ice -name "*.swift")

# Search policy regression tests
Scripts/test-search.sh
```

## Known limitations

- The settings of upstream Ice are not read. Behavior is fixed at compile time.
- The Xcode project has only been built from the command line; open it in Xcode with care.
- Multi-display setups and automatically hidden menu bars have not been tested.

## License and attribution

Ice Ultra Lite is a fork of [Ice](https://github.com/jordanbaird/Ice) by Jordan Baird, and is distributed under the same [GPL-3.0 license](LICENSE). The menu bar item management code originates from Ice.
