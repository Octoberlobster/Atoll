<p align="center">
  <img src=".github/assets/atoll-logo.png" alt="Atoll logo" width="120">
</p>
<h1 align="center">Atoll - DynamicIsland for macOS</h1>

> **Unofficial modified fork:** This repository is maintained by
> [Octoberlobster](https://github.com/Octoberlobster/Atoll) and is based on
> [Ebullioscopic/Atoll](https://github.com/Ebullioscopic/Atoll). It is not an
> official upstream release and is not endorsed by the upstream maintainers or Apple.
> Original authors retain their copyrights. The code remains under the upstream
> GNU GPL v3 terms (including “or later” where specified); third-party components
> and assets retain their respective licenses. See [LICENSE](LICENSE),
> [NOTICE](NOTICE), [COPYRIGHT_ASSETS](COPYRIGHT_ASSETS), and [TRADEMARKS](TRADEMARKS).

### Fork modifications

Changes maintained in this fork include:

- **2026-12-08:** Fixed the lock-screen weather fallback by removing an unsupported
  wttr.in query parameter; added a local signed build/update script with signature
  compatibility checks and backups; clarified fork attribution and release source links.
- **2026-12-08:** Integrated Apple Notes and Reminders, separated Calendar and
  Reminders views/settings, and improved EventKit reconnection and unavailable-data handling.
- **2026-11-16:** Adjusted clipboard shortcuts, lock-screen layout, and local
  development signing settings.
- **2026-10-28:** Added personal-build packaging and installation instructions.

This is a summary; the [commit history](https://github.com/Octoberlobster/Atoll/commits/dev/)
records individual changes and dates. You may use, modify, and redistribute the
GPL-covered code under its license, including for commercial purposes. These
builds are provided without warranty as described in [LICENSE](LICENSE).

<p align="center">
<a href="https://trendshift.io/repositories/15291" target="_blank"><img src="https://trendshift.io/api/badge/repositories/15291" alt="Ebullioscopic%2FAtoll | Trendshift" style="width: 250px; height: 55px;" width="250" height="55"/></a>
</p>
<p align="center">
  <a href="https://github.com/Ebullioscopic/Atoll/stargazers">
    <img src="https://img.shields.io/github/stars/Ebullioscopic/Atoll?style=social" alt="GitHub stars"/>
  </a>
  <a href="https://github.com/Ebullioscopic/Atoll/network/members">
    <img src="https://img.shields.io/github/forks/Ebullioscopic/Atoll?style=social" alt="GitHub forks"/>
  </a>
  <a href="https://github.com/Octoberlobster/Atoll/releases">
    <img src="https://img.shields.io/github/downloads/Octoberlobster/Atoll/total?label=Downloads" alt="GitHub downloads"/>
  </a>
  <a href="https://discord.gg/PaqFkRTDF8">
    <img src="https://dcbadge.limes.pink/api/server/https://discord.gg/PaqFkRTDF8?style=flat" alt="Discord server"/>
  </a>
</p>

<p align="center">
  <a href="https://github.com/sponsors/Ebullioscopic">
    <img src="https://img.shields.io/badge/Sponsor-Ebullioscopic-ff69b4?style=for-the-badge&logo=github" alt="Sponsor Ebullioscopic"/>
  </a>
  <a href="https://github.com/Octoberlobster/Atoll/releases/latest">
    <img src="https://img.shields.io/badge/Download-Atoll%20for%20macOS-0A84FF?style=for-the-badge&logo=apple" alt="Download Atoll for macOS"/>
  </a>
  <a href="https://www.buymeacoffee.com/kryoscopic">
    <img src="https://img.shields.io/badge/Buy%20Me%20A%20Coffee-kryoscopic-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=000000" alt="Buy Me a Coffee for kryoscopic"/>
  </a>
</p>

<p align="center">
  <a href="https://discord.gg/PaqFkRTDF8">Join our Discord community</a>
</p>

Atoll turns the MacBook notch into a focused command surface for media, system insight, and quick utilities. It stays out of the way until needed, then expands with responsive, native SwiftUI animations.

<p align="center">
  <img src="https://i.postimg.cc/t49mW5yN/Screenshot-2026-03-02-at-6-00-22-PM.png" alt="Atoll lock screen" width="920">
</p>





## Highlights
- Media controls for Apple Music, Spotify, Cider, and more with inline previews.
- Live Activities for media playback, Focus, screen recording, privacy indicators, downloads (beta), and battery/charging.
- Lock screen widgets for media, timers, charging, Bluetooth devices, and weather.
- Lightweight system insight for CPU, GPU, memory, network, and disk usage.
- Productivity tools including timers, clipboard history, color picker, and calendar previews.
- Customization for layouts, animations, hover behavior, and shortcut remapping.

## Other Features
- Gesture controls for opening/closing the notch and media navigation.
- Parallax hover interactions with smooth transitions.
- Lock screen appearance and positioning controls for panels and widgets.

<p align="center">
  <img src="https://i.postimg.cc/HkLGn6yH/846F86A4_A2F9_4CD6_BC84_1D720D377728_1_201_a.jpg" alt="Atoll preview" width="920">
</p>

## Requirements
- macOS 14.0 or later (optimised for macOS 15+).
- MacBook with a notch (14/16‑inch MBP across Apple silicon generations).
- Xcode 15+ to build from source.
- Permissions as needed: Accessibility, Camera, Calendar, Screen Recording, Music.

## Installation
1) Download the latest DMG [here](https://github.com/Octoberlobster/Atoll/releases/latest).
2) Open the DMG.
3) Double-click **Install Atoll.command** inside the DMG. Do not double-click
   `Atoll.app` directly.
4) Enter your macOS password when requested.
5) Launch Atoll and grant the requested permissions.

### Gatekeeper notice for personal builds

The personal-use builds are ad-hoc signed. They are not signed with an Apple
Developer ID or notarized by Apple, so macOS can show either of these messages
when `Atoll.app` is opened directly from a browser download:

- “Atoll is damaged and can’t be opened.”
- “Apple could not verify Atoll is free of malware.”

These messages do not mean that the DMG is corrupted. They mean that Gatekeeper
cannot verify the developer identity. The supported installation method for
this personal-use build is **Install Atoll.command**, which copies the app to
`/Applications` and removes the browser quarantine after the copy succeeds.

If macOS also blocks the command file, open **Terminal** and run:

```bash
cd ~/Downloads
xattr -dr com.apple.quarantine "Atoll-<version>.dmg"
```

Open the DMG again and double-click **Install Atoll.command**. Alternatively,
install directly from the repository with:

```bash
cd /path/to/Atoll
./scripts/install_atoll.sh ~/Downloads/Atoll-<version>.dmg
```

The installer removes the downloaded DMG after `/Applications/Atoll.app` has
been verified. Use `--keep-dmg` if you want to retain it.

## Apple Notes Sync

In **Settings → Notes**, enable **Notes** and **Sync with Apple Notes**, then allow
Atoll to control Notes when macOS requests Automation permission. **Sync Now**
retries a failed sync; the settings page also links to Automation settings.

Only the **Atoll** folder in Notes’ **default account** participates. Atoll creates
that folder when exporting the first note. To import existing notes, move them
into this folder in Apple Notes. Other folders are not read or modified.

Titles and plain text sync when you open the notes tab, close its editor, or
choose Sync Now. The visible notes list refreshes every 30 seconds. Changes are
saved locally while typing. Pictures, colors, and pins stay local; text edits
replace rich formatting, and remote notes with attachments must be edited in
Apple Notes. Apple Notes handles any iCloud synchronization for its account.

If both copies changed, Atoll keeps the local edit as a **Conflict copy** and
imports the Apple Notes version. Deleting in Atoll also deletes the linked note
inside the Atoll folder; failed deletions are retried. A note missing from Apple
Notes (including locked or moved notes) keeps its local copy and link, rather
than being automatically deleted or recreated. Unlock or move it back to resume
syncing. To keep a note only in Apple Notes, move it out of the Atoll folder
before deleting its local copy.

For focused regression tests after building, run `./scripts/test_apple_notes.sh`.
This compiles the production sync code and model with a simulated transport; it
checks AppleScript syntax without executing scripts or opening the Atoll app.

## Apple Reminders

Open the **Reminders** tab and choose **Allow Reminders Access**. Atoll uses the
same EventKit data as Apple Reminders: adding or completing a task updates the
selected Apple list directly. Changes from Apple Reminders appear on refresh,
when the app becomes active, and while the tab remains visible. iCloud lists
sync to other devices through the Apple account's existing Reminders settings.
Calendar access is not required for this tab.

Use **Pending**, **Today**, or **Completed**, search, and the list picker to find
tasks, including reminders without due dates. **+** creates a task in a writable
list with an optional date and time. Timed tasks get an Apple Reminders alarm;
notification delivery follows the system's notification settings. Read-only
lists can be viewed but cannot be changed. Open Apple Reminders for advanced
editing, recurring-task rules, attachments, and deletion. You can hide the tab
under **Settings → Reminders → Show Reminders tab**.

Calendar and Reminders have separate top tabs and settings pages. The Calendar
tab shows calendar events and has its own **Show Calendar tab** toggle; it does
not depend on Reminders access or visibility. The existing calendar on Home is
retained and can be controlled separately with **Show calendar on Home**. Both
calendar views show events; tasks and reminder alert controls live in Reminders.
If the calendar connection is unavailable, use **Refresh Calendar** to reconnect;
Atoll distinguishes an unavailable calendar store from a day with no events.
Run `./scripts/test_calendar_access.sh` to check connection, permission changes,
concurrent refreshes, and retry behavior without accessing personal calendars.

Run `./scripts/test_apple_reminders.sh` for isolated regression tests. These use a
simulated repository and never request permission or modify real reminders.

## Build Locally

You can build and run Atoll locally without an Apple Developer Program membership. Local builds are unsigned, so macOS may require you to approve the app the first time it launches.

### Requirements

- macOS 14.0 or later.
- A MacBook with a notch.
- Xcode 15 or later.
- The Metal Toolchain installed in Xcode. In Xcode, open **Xcode → Settings → Components** and install it if Xcode reports that it is missing.

### Build and Run

Clone the repository and open a terminal in the project directory:

```bash
git clone https://github.com/Ebullioscopic/Atoll.git
cd Atoll
```

Select the full Xcode installation, then resolve the Swift Package dependencies:

```bash
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
xcodebuild \
  -resolvePackageDependencies \
  -project DynamicIsland.xcodeproj \
  -scheme DynamicIsland
```

For local development and daily use, build with your Apple Development certificate
so macOS can recognise later versions and retain existing privacy permissions.
In Xcode, select your team under the app target's **Signing & Capabilities** for
Release, and create an Apple Development certificate in **Settings → Accounts →
Manage Certificates** if needed. Then run:

```bash
bash scripts/update_local.sh
```

This builds and validates the Release app without replacing the installed app.
To build and update `/Applications/Atoll.app`:

```bash
bash scripts/update_local.sh --install
```

When migrating from an ad-hoc or differently signed installation for the first
time, run `bash scripts/update_local.sh --install --accept-signing-change`.
macOS may ask for permissions once more during this migration. Subsequent updates
check both versions' signing requirements and stop if the identity changes.
Keep using the same signing certificate and Release Bundle ID; the Debug app has
its own Bundle ID and independent permissions. The updater retains a backup of
the previous app and never resets privacy permissions. Run it as your normal user,
with write access to `/Applications`, not with `sudo`.

For an unsigned build only (not recommended for daily use; rebuilding can cause
privacy prompts to recur):

```bash
rm -rf build/DerivedData

xcodebuild \
  -project DynamicIsland.xcodeproj \
  -scheme DynamicIsland \
  -configuration Release \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build
```

The app is created at `build/DerivedData/Build/Products/Release/Atoll.app`. Run it with:

```bash
open "build/DerivedData/Build/Products/Release/Atoll.app"
```

If macOS blocks the unsigned app, remove the quarantine attribute only after verifying that you built the app from source:

```bash
xattr -dr com.apple.quarantine \
  "build/DerivedData/Build/Products/Release/Atoll.app"
open "build/DerivedData/Build/Products/Release/Atoll.app"
```

You can also open `DynamicIsland.xcodeproj` in Xcode, select the `DynamicIsland` scheme and `My Mac` destination, then press **Command-R**.

### Install the Local Build

To replace an existing local installation:

```bash
killall Atoll 2>/dev/null || true
sudo rm -rf "/Applications/Atoll.app"
sudo cp -R \
  "build/DerivedData/Build/Products/Release/Atoll.app" \
  "/Applications/Atoll.app"
sudo xattr -dr com.apple.quarantine "/Applications/Atoll.app"
open -a Atoll
```

To install a downloaded DMG and remove the DMG and temporary mounted files automatically,
run the repository's installer. The source DMG is deleted only after
`/Applications/Atoll.app` has been verified:

```bash
./scripts/install_atoll.sh "/path/to/Atoll-<version>.dmg"
```

For a locally built app, install it and remove the generated DerivedData after
the copy succeeds:

```bash
./scripts/install_atoll.sh \
  --clean-build \
  "build/DerivedData/Build/Products/Release/Atoll.app"
```

The script keeps the repository and `/Applications/Atoll.app`. Use
`--keep-dmg` when the downloaded DMG must be retained.

Unsigned local builds are intended for personal use. A Developer ID certificate and Apple notarization are required for distributing an app that installs without Gatekeeper warnings on other Macs.

### Download an Automated Unsigned Build

Every push to the `dev` branch runs the **Unsigned Release** GitHub Actions workflow. When it succeeds, open the repository's [Releases page](https://github.com/Octoberlobster/Atoll/releases) and download the newest prerelease DMG. You can also run the workflow manually from the **Actions** tab.

These builds do not require an Apple Developer Program membership, but macOS may show a Gatekeeper warning the first time the app is opened.

## Quick Start
- Hover near the notch to expand; click to enter controls.
- Use tabs for Media, Stats, Timers, Clipboard, and more.
- Adjust layout, appearance, and shortcuts from Settings.
- Add files to Shelf from Terminal: `open -a Atoll /path/to/file`.

## Settings
- Choose appearance, animation style, and per‑feature toggles.
- Remap global shortcuts and adjust hover behaviour.
- Enable lock screen widgets and select data sources.

## Gesture Controls
- Two-finger swipe down to open the notch when hover-to-open is disabled; swipe up to close.
- Enable horizontal media gestures in **Settings → General → Gesture control** to turn the music pane into a trackpad for previous/next or ±10 second seeks.
- Pick the gesture skip behaviour (track vs ±10s) independently from the skip button configuration so swipes can scrub while buttons change tracks—or vice versa.
- Horizontal swipes trigger the same haptics and button animations you see in the notch, keeping visual feedback consistent with tap interactions.

## Troubleshooting (Basics)
- After granting Accessibility or Screen Recording, quit and relaunch the app.
- If metrics are empty, enable categories in Settings → Stats.
- Media not responding: verify player is active and Music permission is granted.

## License
Atoll is released under the GPL v3 License. Refer to [LICENSE](LICENSE) for the full terms.
Preserve the original copyright and license notices when redistributing this fork,
and identify further modifications and their dates. Third-party components and
assets retain their own terms; the GPL notice does not relicense those materials
or grant rights to third-party trademarks.

If you distribute a compiled version, also provide the corresponding source for
that exact version, including your modifications and the necessary build/install
scripts, in accordance with GPL v3 section 6. Fork release notes link to the build
commit and its source archive. Local builds use the signing instructions above;
users sign with their own development certificates.

## Acknowledgments

Atoll builds upon the work of several open-source projects and draws inspiration from innovative macOS applications:

- [**Boring.Notch**](https://github.com/TheBoredTeam/boring.notch) - foundational codebase that provided the initial media player integration, AirDrop surface implementation, file dock functionality, and calendar event display. Major architectural patterns and notch interaction models were adapted from this project.

- [**Alcove**](https://tryalcove.com) - primary inspiration for the Minimalistic Mode interface design and the conceptual framework for lock screen widget integration that informed Atoll's compact layout strategy.

- [**Stats**](https://github.com/exelban/stats) - source implementation for CPU temperature monitoring via SMC (System Management Controller) access, frequency sampling through IOReport bindings, and per-core CPU utilisation tracking. The system metrics collection architecture derives from Stats project readers.

- [**Open Meteo**](https://open-meteo.com) - weather apis for the lock screen widgets

- [**SkyLightWindow**](https://github.com/Lakr233/SkyLightWindow) - window rendering for Lock Screen Widgets

- [**rtaudio**](https://github.com/ZephyrCodesStuff/rtaudio) - Live music visualizer using C++ was adapted from this project

- [**SwiftTerm**](https://github.com/migueldeicaza/SwiftTerm) - Terminal tab implementation in the standard mode was adapted from this project

- [**DynamicNotch**](https://github.com/jackson-storm/DynamicNotch) - thanks DynamicNotch for letting us use their battery huds

- Wick - Thanks Nate for allowing us to replicate the iOS like Timer design for the Lock Screen Widget

- [**OpenUsage**](https://github.com/robinebers/openusage) - LLM Usage Tracking features

- [**OpenRouter**](https://openrouter.ai) - API for getting automated model pricing

## Contributors

<a href="https://github.com/Ebullioscopic/Atoll/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=Ebullioscopic/Atoll" />
</a>

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=Ebullioscopic/Atoll&type=timeline&legend=top-left)](https://www.star-history.com/#Ebullioscopic/Atoll&type=timeline&legend=top-left)

## Updating Existing Clones
For this fork, keep `origin` pointed at the fork and use `upstream` for the original project:

```bash
git remote set-url origin https://github.com/Octoberlobster/Atoll.git
# Add this remote only if it does not already exist:
git remote add upstream https://github.com/Ebullioscopic/Atoll.git
```

A heartfelt thanks to [TheBoredTeam](https://github.com/TheBoredTeam) for being supportive and being totally awesome, Atoll would not have been possible without Boring.Notch

---

<p align="center">
  <img src=".github/assets/iosdevcentre.jpeg" alt="iOS Development Centre exterior" width="420">
  <br>
  <sub>Backed by</sub>
  <br>
  <strong>iOS Development Centre</strong>
  <br>
  Powered by Apple and Infosys
  <br>
  SRM Institute of Science and Technology, Chennai, India
</p>

<p align="center">
  <a href="https://buymeacoffee.com/kryoscopic">
    <img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" width="200" />
  </a>
</p>

<p align="center">
  Your support helps fund teaching children software development.
</p>
