# Fluent Cursor

**Multiple displays. One continuous surface.**

A macOS menu bar app that keeps your mouse pointer aligned as it moves between monitors with different sizes, resolutions, scaling settings or orientations.

[Download for Mac](https://github.com/andriy-mazur/fluent-cursor/releases/latest) · [Quick setup](#quick-setup) · [Permissions](#privacy-and-permissions) · [Build from source](docs/guide.md#build-and-run)

![A pointer travels up from a laptop centered below a wide display, then right to a portrait monitor](docs/desk.svg)

## Why use it?

Put a portrait monitor next to a landscape display. Their edges may line up perfectly on your desk, yet macOS can make the cursor jump vertically or get stuck halfway along the edge. Fluent Cursor uses two alignment points to match what you see on your desk.

- **Less mouse travel.** Move straight across a shared edge. Outside the physical overlap, the pointer goes to the nearest reachable point. You can drag a window across with the left mouse button held down.
- **Keep your display settings.** No changes to resolution, scaling or the arrangement in System Settings.
- **Calibrate once per layout.** Saved profiles switch automatically when displays connect or disconnect. Side-by-side, stacked and portrait displays are supported.
- **Local and lightweight.** Native Swift and AppKit. No account, network traffic, analytics, global keyboard hooks or screen recording. Mouse access is required.

## Download

Download the **macOS universal ZIP** from [GitHub Releases](https://github.com/andriy-mazur/fluent-cursor/releases/latest). Choose the app ZIP under **Assets**, unzip it, move **Fluent Cursor.app** to Applications and open it. No compiler or terminal is needed.

> [!IMPORTANT]
> The preview build is ad hoc signed. It has no Apple Developer ID signature or notarization, so macOS may block it at first launch. Only open software you trust. You can inspect the source and [build it locally](docs/guide.md#build-and-run). Do not disable Gatekeeper.

The ZIP targets macOS 14 or later and contains Apple Silicon and Intel binaries. Tested on Apple Silicon. Intel hardware and older macOS versions have not been tested.

## Quick setup

1. Connect your displays in extended desktop mode. Click the overlapping screens in the menu bar and choose **Calibrate Displays…**.
2. Leave the directions unchanged and click **Calibrate**. For each pair, line up the green guide with the outer edge of the yellow strip on the neighboring display. Click the screen with the green line. Use **Swap sides** if the guides are on the wrong screens.
3. Repeat for the opposite edge, then choose **Save calibration**. Move the pointer back and forth near the top, middle and bottom of the shared edge.

![Fluent Cursor calibration window with a laptop under the main display and a portrait monitor on the right](docs/calibrate.png)

For stacked displays, match the left and right edges. To restrict a particular route, [customize directions](docs/guide.md#calibrate-displays). The app corrects movement after observing it, so a blocked crossing can briefly appear on the other screen.

**Pause** restores normal macOS movement. **Resume** reactivates correction. To start the downloaded app at login, add it to Login Items in System Settings. The ZIP installs no background service.

## Privacy and permissions

Fluent Cursor checks whether macOS allows it to observe mouse movement and post pointer movements. **No permission prompts at startup.** If both checks pass, there is nothing to grant.

If you see a warning triangle and **Paused**, choose **Set Up Mouse Access…**. Only **Request Access** invokes a system request for the missing capability. Leave **System & App Protection Override** off. [Mouse access troubleshooting](docs/guide.md#privacy-and-permissions)

Calibration stays in JSON files under `~/Library/Application Support/Fluent Cursor/Profiles/`. You can [name a profile](docs/guide.md#name-a-profile) or [edit the ranges](docs/guide.md#json-reference) by hand. Normal setup needs no file editing.

## Feedback

[Report an issue](https://github.com/andriy-mazur/fluent-cursor/issues) with your macOS version, display arrangement, scaling, which edge you crossed and whether you were dragging. A simple sketch is enough. Remove personal details before sharing screenshots or files.

[Contributing](CONTRIBUTING.md) · [Full guide and CLI](docs/guide.md) · [MIT license](LICENSE)
