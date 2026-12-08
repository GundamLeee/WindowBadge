# WindowBadge

**English** · [简体中文](README.zh-CN.md) · [Download for Apple silicon](https://github.com/GundamLeee/WindowBadge/releases/latest)

WindowBadge adds an app icon to the upper-left corner of each window in macOS Mission Control. Swipe up as usual, spot the app you want, and click anywhere on its thumbnail.

![WindowBadge icons appearing on sample Finder, Notes, Safari and Terminal windows](docs/demo.gif)

*Illustration using sample windows and the app’s badge renderer. [Static preview](docs/preview.png).*

## Getting started

Requires **macOS 27 or later** and an **Apple silicon** Mac. The menu follows your system language and supports English and Simplified Chinese.

1. Quit any earlier copy, including 窗口角标. Download the app ZIP from [Releases](https://github.com/GundamLeee/WindowBadge/releases/latest), unzip it, and move **WindowBadge.app** to Applications.
2. Open WindowBadge. Look for the window outline with a dot in the menu bar.
3. Allow **WindowBadge** in System Settings → Privacy & Security → Accessibility. On some versions, the panel is called Device Control & Data Access. If you used the earlier Chinese build, the new app needs its own permission.
4. Open Mission Control. Choose **32, 40, 48, or 56 pt** in the menu to adjust badge size. The default is 40 pt.

**After an update**, if badges appear late or the entry animation is missing, macOS may still show the previous build’s Accessibility permission as enabled. Select WindowBadge in Accessibility, click **−** to remove its permission entry, then click **+** to add `/Applications/WindowBadge.app` and enable it again.

The downloadable app is ad-hoc signed and has not been notarized by Apple. macOS may block it on first launch. You can also [build it locally](#build-from-source).

<img src="docs/menu-en.png" width="440" alt="WindowBadge menu with Pause Badges, four sizes and Quit WindowBadge">

## When do badges appear?

WindowBadge prepares the icons while you swipe. It waits for Mission Control to commit to opening before showing them, so reversing a partial gesture leaves the desktop clear. The slide and scale animation targets a finish about 220 ms after confirmation. Timing varies with the gesture. Reduce Motion skips the animation.

Badges let clicks pass through. Pressing Esc dismisses them. Without Accessibility permission, the app waits for the layout to settle before placing icons. WindowBadge uses macOS window and accessibility metadata locally. It does not record the screen, save keystrokes, or send data over the network.

### Limitations

- The app relies on how macOS exposes Mission Control windows. System updates can change this behavior.
- Windows belonging to the same app share one icon. Their starting positions are estimated, particularly across Spaces.
- If icons appear late, check the permission for **WindowBadge** and make sure only one copy is running. **Pause Badges** stops the overlay without quitting.

## Build from source

Use Xcode Command Line Tools with the macOS 27 SDK and Swift 6 in a logged-in Mac desktop session.

```sh
git clone https://github.com/GundamLeee/WindowBadge.git
cd WindowBadge
./build.sh
./Tests/run.sh
open build/WindowBadge.app
```

The tests use a temporary app bundle to check both languages, hidden preloading, cancellation, reentry, and the fallback layout check. They do not simulate physical trackpad gestures.

## License and credits

[MIT](LICENSE). The Accessibility helpers are adapted from Minung Han’s [Mission Control Labels](https://github.com/hmu332233/mission-control-labels). See [third-party notices](THIRD-PARTY-NOTICES). App icons in the illustration belong to their respective owners.
