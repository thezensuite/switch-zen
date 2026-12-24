<p align="center">
  <img src="Resources/AppIcon.png" width="108" alt="SwitchZen icon">
</p>
<h1 align="center">SwitchZen</h1>
<p align="center">A quieter ⌘Tab for macOS.</p>
<p align="center">macOS 14+ · Apple Silicon & Intel · English · GPL-3.0-only</p>

![SwitchZen showing the search bar and six example apps with Notes selected](docs/switcher.png)

Keep the apps you use in the switcher. Hide the ones you leave running in the background.

SwitchZen shows one icon per app by default. If two of your three browser windows are minimized, switching takes you to the remaining window. Minimize the last one and the browser leaves the strip. You can also exclude specific apps, skip apps hidden with ⌘H, or switch between individual windows.

## Installation

[Latest release and downloads](https://github.com/thezensuite/switch-zen/releases/latest)

<!-- zen-downloads -->
<!-- /zen-downloads -->

Requires macOS 14 Sonoma or later. The same disk image works on Apple Silicon and Intel Macs. You don’t need Xcode to install it.

1. Download the DMG under **Assets** on the latest release page. The source archives contain code only.
2. Open the DMG, drag **SwitchZen** onto **Applications**, then eject the disk image.
3. Open **SwitchZen** from Applications. Look for the three-bar icon in the menu bar.

<details>
<summary>Optional download integrity check</summary>

Download both the DMG and the matching <code>.sha256</code> file to Downloads. Run the following command in Terminal, replacing <code>VERSION</code> with the version you downloaded. Check that the result ends in <code>OK</code>.

```sh
cd ~/Downloads
shasum -a 256 -c SwitchZen-VERSION.dmg.sha256
```

</details>

### Set up switching

1. Choose **Open Accessibility settings** and enable **SwitchZen** in **System Settings → Privacy & Security → Accessibility**. If it’s missing, click **+** and select the app in Applications. Choose **Not now** to try basic app switching with ⌃⌥Tab without this permission.
2. Right-click the menu bar icon and choose **Excluded Apps**. Check the apps you want to leave out.
3. Hold ⌘ and press Tab. Move the pointer over an icon or keep pressing Tab. Release ⌘ to switch.

To use the system switcher again, uncheck **Settings → Switcher → Replace macOS ⌘Tab** or quit the app. Your keyboard mappings stay unchanged.

### Update

Sparkle checks GitHub Releases daily and downloads signed updates for installation on quit. Open **Settings → System** to disable **Auto Update** or use **Check Now**. Both the feed and disk image must pass signature verification.

## Controls

Left-click the menu bar icon to open Search All Apps. Right-click for quick actions, settings and quit.

The table shows the defaults. In **Settings → Switcher → Switcher shortcuts**, click a shortcut and press the new keys. Press Esc to cancel, or click the reset arrow to restore that row. Each shortcut is saved locally.

- **Alternate switcher** opens SwitchZen from any app. Include Control, Option or Command, for example ⌥K. Add Shift to cycle backward. If Shift is part of your shortcut, use ← to go back. Release Option to switch, or Control if Option is absent, or Command if neither is used. Registration failures keep the previous shortcut. A global shortcut can override a regular app command.
- **Search** and **Show windows during ⌘Tab** work inside the switcher. Press a key such as F or W. Command is already held during ⌘Tab. The search bar and window badge show the new keys. App letters and occupied switcher keys are unavailable.

Once the search field is active, ⌘A selects the query. Use ⌘X, ⌘C, ⌘V, ⌘Z and ⇧⌘Z to edit it. App letters only run while cycling.

With **One icon per app** enabled, hold ⌘ and press Tab to select an app. A **↓ 3** badge means three windows match your filters. Press ↓ to open the list with the most recent match selected. Use ↑ or ↓ to choose a window, then release ⌘ to switch. With only one match, the badge stays hidden and ↓ leaves the selection in place.

| Input | Action |
|---|---|
| Command + Tab / Command + Shift + Tab | Close the window list and cycle forward / backward. Release Command to switch |
| Down during grouped Command + Tab | Show the selected app’s matching windows |
| Up / Down in the window list | Cycle through this app’s windows |
| Control + Option + Tab | Cycle forward. Keep Option held to keep the panel open |
| Control + Option + Shift + Tab | Cycle backward |
| Release Option | Switch to the selection |
| Click the search bar or press / in either switcher, or press Space during Control + Option + Tab | Keep the panel open for search. Release modifiers before typing |
| Left / Right while cycling | Close the window list and move across the icon strip |
| Up / Down in search, individual window mode or Control + Option + Tab | Move to the previous / next result |
| Return / Esc | Confirm the selection / cancel the entire switch |
| Hover over an icon or window | Select it. Release the held modifier or press Return in search to switch |
| Click an icon or window | Switch immediately |
| Assigned letter while cycling | Select that app. Release the held modifier to switch, or press Esc to cancel |
| Command + M | Toggle minimization of the selected window |
| Menu → Current App Windows | Limit search to the frontmost app |

## Settings

Right-click the menu bar icon and choose **Settings…**. Settings always opens on **Switcher**. Choose an icon size, change grouping and record the switcher shortcuts here. **System** contains login, Accessibility and update controls. **Window Filters** controls which windows appear. **Excluded Apps** and **App Rules** are directly accessible from the menu.

- **Launch at login** registers the installed app with macOS. If approval is pending, choose **Approve in Login Items…**.
- The switcher follows the system appearance. Drag **Icon size** to set a tile size from 64 to 144 pt. The number updates as you drag. Reset to fit more apps automatically, up to 112 pt. Existing Small, Medium and Large choices carry over as 72, 96 and 128 pt.
- Turn off **Always show search bar** for a compact switcher. Press / while cycling to open search even when the bar is hidden.
- **Minimized windows** and **Hidden apps** each offer Show, Show last and Exclude. An ordinary matching window takes priority over a deferred one when grouping.
- **App Rules → an app → Switcher letter** assigns an optional A–Z shortcut. Choose **None** to clear it. Letters already assigned to another app are unavailable. During ⌘Tab or ⌃⌥Tab, press the letter shown on the icon to jump to the first eligible result for that app. Use Shift-M during ⌘Tab to preserve ⌘M for minimization. During ⌃⌥Tab you can keep both modifiers down or release Control first. SwitchZen temporarily registers the alternate modifier combination only for assigned apps in the current list and removes them on search or dismissal. If another utility owns a combination, release Control and keep Option held. Letters never launch apps or intercept typing outside the held switcher.
- **App rules** lets you exclude full-screen windows, apps without windows, or windows matching a case-insensitive title fragment per app. You can also pause both shortcuts while the app is active or in full screen. Reset clears that app’s rule. Global exclusions still apply.
- **Only on display under pointer** checks the window center. **Only windows on visible desktops** matches on-screen windows by process and bounds. This excludes hidden and minimized windows and can confuse identically positioned windows from the same app on different desktops. Both filters omit windows with unknown geometry.

## Filters

By default the palette shows one icon per app, skipping minimized windows and apps without eligible windows. The most recent matching window represents each app. Minimizing every window removes that app even if the windowless filter is off. Use the menu to toggle grouping, windowless apps, minimized windows and hidden apps independently. Current-app search lists individual windows and respects exclusions.

Use **Excluded Apps** to check apps to exclude. **Choose other apps…** adds apps from disk. Uncheck an app to restore it, even if it has quit. Preferences are local and survive relaunches.

With Accessibility enabled, SwitchZen handles Command + Tab and Command + Shift + Tab while running. Uncheck **Settings → Switcher → Replace macOS ⌘Tab** to restore the native switcher immediately. The app leaves hardware modifier mappings and system shortcut preferences untouched. The event tap checks Tab key codes and modifiers. It does not record typed text. If the tap is unavailable, the native switcher remains available.

By default, the search bar stays visible above the icons. While cycling, letters still select assigned apps. Click the bar or press /, release the modifiers and type to list every matching window, including multiple windows of one app. Clear the search to return to your usual grouping. With Accessibility off, only app names are searched. Each space-separated token must match the app name or window title. Literal matches come before initials such as “vs” for Visual Studio Code or “gc” for Google Chrome within each priority group. **Show last** still takes precedence. Search does not save queries or learn from past selections.

On one display, identical window titles in the same app show only a number such as **#1** or **#2**. On multiple displays, the label shows the display containing the window center. A number distinguishes unknown or repeated display names. This number is not a desktop identifier.

The hotkeys leave Option + Tab available for other utilities. If registration fails, the menu displays a conflict warning and search remains available.

## Privacy and limitations

No accounts, telemetry or screen recording. Update checks and downloads contact GitHub Releases. Accessibility provides window titles, focus and minimized state. The switcher runs locally. Preferences, exclusions and any title fragments you enter in rules are saved locally.

The serial inventory queue samples foreground focus every 500 ms and refreshes windows on observed changes or approximately every 1.5 seconds. Window identities use CFEqual on AX elements. In window mode an unanswered AX query or empty window array is treated as windowless until the next scan. Without permission, window-based filters are suspended. The strip stays fixed during selection. When you confirm a choice, SwitchZen rechecks the window. If it closed or no longer matches your filters, a grouped app choice can switch to another matching window in the same process. A specific window choice is canceled instead. Window titles remain in memory and are never written to disk by the app.

Focus history starts at launch. Rapid changes between samples can be missed. Only windows exposed by each app's AX interface are included. Other Spaces, tab groups, minimized windows and full-screen windows depend on the owning app. No private WindowServer APIs or thumbnails are used.

For a smoke check, quit SwitchZen, then run `open -n -W --stdout /tmp/switchzen-smoke.log /Applications/SwitchZen.app --args --smoke` and inspect the log. Expect two hotkeys, a visible key panel and a nonempty list. AX indicates window-mode permission. The check exercises selection and an empty query result without committing a window switch.

## Testing

See the [end-to-end test guide](Tests/E2E.md) for Smoke, Full and individual cases. Use `./Tests/Live/window-choice.sh --fixtures` to open disposable apps for interactive switching tests.

Run `./Tests/Live/window-choice.sh` on an idle Mac with SwitchZen running. Both the terminal and SwitchZen need Accessibility access. Enable Command-Tab, app grouping and the filter that hides minimized windows.

The test opens two temporary apps and sends Command-Tab. It minimizes the selected test window while Command is held, then checks that the other window of the same app receives focus and the first stays minimized. Leave the keyboard and mouse idle until it finishes. Exit code 2 means the setup was incomplete or the run was interrupted.

## Build and distribution

Use Xcode 15.4 or newer to build from source.

```sh
git clone https://github.com/thezensuite/switch-zen.git
cd switch-zen
swift test
./build.sh dev
open dist/dev/SwitchZen-*-dev.dmg
```

All modes build both arm64 and x86_64. Each writes an app, a disk image with an Applications shortcut, and a SHA-256 checksum under `dist/<mode>/`.

| Command | Purpose |
|---|---|
| `./build.sh dev` | Ad hoc build for testing. CI produces this artifact only. Rebuilds can invalidate Accessibility access. |
| `SIGN_IDENTITY='…' ./build.sh local` | Use the same persistent signing identity in your keychain for every local build. Do not distribute these images. |
| `SIGN_IDENTITY='Developer ID Application: …' NOTARY_PROFILE='…' ./build.sh release` | Sign the app and DMG, submit the DMG for notarization, staple and validate the ticket, then assess with Gatekeeper. |

For release builds, provision a Developer ID Application identity with its private key and an [Apple notarytool keychain profile](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) on the signing Mac. Keep credentials outside the repo. Forks must replace the bundle identifier, update URLs and public key before distribution.

Keep the bundle ID and signing team consistent across releases. Compare `codesign -dr -` on successive app bundles and test updating a previously authorized copy on a separate Mac before publishing. The app does not modify the macOS privacy database. See [Apple's code requirement guide](https://developer.apple.com/documentation/security/applying-code-requirements).

### Shared interface

Left-click opens app search. Right-click or Control-click opens the menu. Press ⌘, from the panel or choose **Settings…**. Each settings session starts on **Switcher** and ends with **System**. Press Escape to dismiss the panel without selecting anything.

The app pins [ZenKit](https://github.com/thezensuite/zen-kit) in Swift Package Manager. Follow the [design conventions](https://github.com/thezensuite/zen-kit/blob/4eb95e10f4e1dd7498ae991f3deb5f611bd3ff14/DESIGN.md) for shared controls and icon exports. Product behavior stays in this repository. See [ZenApp.json](ZenApp.json) and [the light and dark settings snapshots](Tests/References).

Run `swift test` for the logic and offscreen UI tests. CI runs on Apple silicon and Intel for macOS 15 and 26, and on Apple silicon for macOS 27. Each host compares synthetic views against its reviewed [reference set](https://github.com/thezensuite/zen-kit/blob/4eb95e10f4e1dd7498ae991f3deb5f611bd3ff14/DESIGN.md#compatibility), checks the deployment target of both slices of the universal app and verifies the disk image checksum. Test macOS 14 separately on a Mac or VM running Sonoma. Run `python3 -B Tests/verify_app.py` after resolving dependencies to check metadata, the icon master and tracked text. [Device E2E](Tests/E2E.md) is separate.

### App identity

The standalone app and its Zen Suite module use `com.thezensuite.SwitchZen`. SwitchZen reads only its own settings. The feed and disk image use the same Sparkle signing key.

### Release automation

Releases are explicit. Follow the [release workflow](ci/README.md) to rehearse a signed and notarized build, then publish the same verified files. Merging into `main` does not publish an update.

For a local rehearsal, run `./release.py patch` on a clean feature branch with the [local signing account configured](ci/README.md#one-time-setup). To submit a local candidate to Apple without publishing, set `SIGN_IDENTITY` to the full Developer ID Application identity and `NOTARY_PROFILE` to the name of a local notarytool Keychain profile, then run `./release.py patch --notarize`. The script verifies the stapled DMG before generating the checksum and Sparkle signatures. Keep local artifacts in `dist/releases/`. The legacy local publication command requires direct branch updates and is incompatible with protected main.

## License

Starting with v0.5.1, SwitchZen is licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`). Earlier releases through v0.5.0 retain their MIT terms. The [notices](NOTICE) preserve the original copyright and permission notice.

For the corresponding source, open the [release for your version](https://github.com/thezensuite/switch-zen/releases) and download **Source code (zip)** or **Source code (tar.gz)**. The app includes the license and notices for SwitchZen, ZenKit and Sparkle in `Contents/Resources`.

---

Part of [Zen Suite](https://github.com/thezensuite).

## Standalone app and library

The SwitchZen executable and an embedding host use the same SwitchZenModule library product.
Import `SwitchZenModule` and `ZenModule`, then register `SwitchZenModule()` with `ZenModuleHost`.
Registration is inert. Start shared services once in the host, enable the module explicitly,
and await disable or shutdown before discarding it. Embedded settings use an isolated domain.
The standalone launcher retains the existing app identity, updater and settings.
Use the full ZenKit revision in Package.swift across all feature dependencies until the module API is tagged.

### Optional product events

This build does not enable product events. If explicitly configured, SwitchZen reports a verified action directly through ZenKit with a standalone or plug-in label. Standalone launch is a separate event. The shared random ID comes from the signed host's local Keychain group. The legacy Suite notification path is mutually exclusive with direct delivery. See [ZenKit configuration](https://github.com/thezensuite/zen-kit/blob/4eb95e10f4e1dd7498ae991f3deb5f611bd3ff14/PRODUCT_EVENTS.md).
