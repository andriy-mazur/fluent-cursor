# Fluent Cursor guide

## Calibrate displays

Choose **Calibrate Displays…** from the menu, then click **Calibrate**. Most setups work best with movement in both directions. The map shows your macOS arrangement and uses any directions already saved in your profile.

Normally the mouse pointer can move across the shared edge of two displays in either direction. To allow movement in only one direction or block that edge, select **Customize how the mouse pointer moves between displays**. The gray outlines show the current directions. The controls turn mint, yellow or red when you enable customization. Click an arrow and choose **Both directions**, **Off**, or a direction by display name. Clear the checkbox to use your saved directions instead of the pending edits.

![Editing pointer directions](directions.png)

- **Save Directions** appears after you change a direction. It keeps the existing calibration. **Cancel** leaves the file unchanged.
- **Calibrate** guides you through aligning the green and yellow lines on neighboring displays. Disabled crossings are skipped. The changes take effect only after you save the final review.
- If several displays share an edge, the closest permitted overlap wins. For example, if a laptop is below two monitors, blocking the path from the laptop to the right monitor routes upward crossings to the left one. If no permitted neighbor remains on that side, the app corrects a native crossing back to the original screen edge. Because the listener is passive, a brief excursion is possible. These rules apply to movement and left-button dragging while correction is active. Use **Pause** to allow normal macOS movement.
- The app warns if a direction choice can leave a display unreachable. A screen arrangement change while the map is open requires reopening the map.

The app pauses cursor correction while you align the guides. Only the two displays being measured are dimmed. The green line follows the pointer on the selected display. The yellow strip stays on the other display when you move across screens. Use **Swap sides** to reverse their roles. Aim at the outer edge of the strip.

1. **Top.** Move onto the monitor whose top edge is higher. Line up the green guide with the yellow line at the top of the other display. Click once anywhere along the green line.
2. **Bottom.** Move onto the monitor whose bottom edge is lower. Match the yellow line at the bottom of the other display and click. Both clicks may be on the same monitor.
3. For stacked displays, use the vertical guides to align the left edges first and then the right edges. Repeat for the next pair. Use **Back** or right-click to undo the last point. **Esc** or **Cancel** discards unsaved measurements. Each pair must have a positive overlap.
4. Review the two ranges for each pair and choose **Save calibration**. The previous profile is copied to a sibling file with the extension `.bak`. It is replaced on the next save. Notifications without geometry changes are ignored. A persistent layout change cancels calibration with a visible explanation. A changed profile prevents saving. The menu app reloads the profile after calibration and respects a manual pause.

## Privacy and permissions

**No permission prompts at startup.** Fluent Cursor checks whether macOS lets it observe mouse movement and post pointer movements. If both are available, there is nothing to set up. The app never changes privacy settings on your behalf.

Fluent Cursor runs locally. It does not monitor your keyboard globally, record your screen, control other apps’ windows or send data over the network.

### If the menu shows Paused because mouse access is unavailable

1. Click the warning triangle in the menu bar and choose **Set Up Mouse Access…**. The window shows both checks and explains the first missing capability.
2. Click **Request Access** to ask macOS for that capability only. If no prompt appears, choose **Open Privacy & Security**. For mouse observation, look for **Input Monitoring**. For pointer movement, follow the macOS event posting prompt. Leave **System & App Protection Override** off.
3. Click **Check Again**. If another capability is missing, review it separately. Once both checks pass, the window closes and Fluent Cursor retries automatically. If macOS asks you to quit, reopen Fluent Cursor from your Applications folder.

**Close** skips setup. While access is missing, macOS handles the pointer normally. A terminal session and a launch at login can have different access. Use the installed app’s menu to check that copy. The command-line tools never request access.

## Menu bar and login

Click the overlapping displays in the macOS menu bar to open Fluent Cursor. **Menu Bar Icon** offers Color (default) and Monochrome. **Show App Name** adds a text label. Appearance preferences are saved independently of display profiles. **Pause** stops listening and **Resume** reconnects. **Reload Profile from File** rereads the JSON file. **Show Profile File in Finder** locates it. **Quit Fluent Cursor** exits until you open it again or sign in.

## Automatic display profiles

The menu app selects a separate profile at launch, on display changes and after wake. Close the laptop lid while two external displays stay active and their two-screen profile loads. Reopen the lid and the three-screen settings return. With only one screen, correction goes idle. A manual pause stays in effect across changes.

Profiles live in `~/Library/Application Support/Fluent Cursor/Profiles/`. **Show Profile File in Finder** selects the active JSON file. **Reload Profile from File** rereads that file. Use **Calibrate Displays…** to adjust just the current arrangement. Saving makes a separate backup beside that profile.

The profile key includes display UUIDs when available, macOS names, rotation and the neighboring edges. Resolution, absolute origin and display enumeration order do not affect the key as long as the neighbors stay the same. A dock that changes reported identifiers can produce a new profile. A change in physical alignment that leaves the macOS arrangement unchanged requires recalibration.

A new profile reuses matching pairs from the previous arrangement and, if supplied on the command line, a seed file. New neighbors use the suggested overlap. Stored profiles always take precedence, even after restart. The original template remains unchanged. The standalone CLI commands `run`, `check`, `calibrate` and `setup` still operate on the named file for manual testing. Use `make menu` for automatic switching.

### Name a profile

Choose **Show Profile File in Finder** and edit the JSON file. Add an optional top-level `"name": "Home office",` before `"links"`. Save the file and choose **Reload Profile from File**. The menu heading shows **Fluent Cursor · Home office**. Omit the name for a plain **Fluent Cursor** heading. Renaming a profile does not affect automatic selection or the file name.

### Try setup from scratch

**Try Fresh Setup…** opens the display map for your actual screens with default transitions and no inherited measurements. Cancel to keep using your current settings. Saving switches to a temporary profile in a separate folder. **Return to Saved Profile** or restart the app to restore your normal profiles. This tests calibration without changing macOS settings, permissions or the installed login item.

## Build and run

Use a recent Swift toolchain and Apple Command Line Tools. The project uses AppKit and Core Graphics without third-party packages. Run these commands at the repository root.

```sh
make test
make app
open ".build/native/Fluent Cursor.app"
```

- `make app` builds a local app for the current Mac. Quit other copies before launching it.
- `make release` runs the tests and builds the universal ZIP and SHA256SUMS in `.build/universal/`. Packaging uses an ad hoc signature. It does not notarize the app.
- `make install-menu` is an optional developer installer. It copies the native app to `~/Applications` and creates `~/Library/LaunchAgents/local.fluent-cursor.plist` to launch at the next login. To disable this method, move the plist out of LaunchAgents and quit the app. Avoid enabling a second login item. Diagnostic output goes to `~/Library/Logs/FluentCursor.log`.
- `bash Design/build-icon.sh` rebuilds the bundled icon from [the artwork](../Design/FluentCursor.svg). Only this step needs librsvg.

## Terminal commands

For standalone testing, quit the menu app first. Start with `make list` and `make setup` to generate a local file for your displays. Run the remaining commands individually. CLI files are separate from the automatic profiles.

```sh
make setup
make calibrate
.build/fluent-cursor check cursor.json
.build/fluent-cursor run cursor.json --probe
make menu ARGS=cursor.json
```

Omit the profile argument to use `cursor.json`. Standalone calibration exits after saving or cancelling. Use it with cursor correction stopped. The menu version handles pause and resume for you. The probe creates and tests a passive mouse listener and recovers from a simulated timeout without posting cursor movements.

- `make list` shows display names, logical sizes, orientation and origins. Repeated names get suffixes such as `#1` and `#2` in left-to-right order, then top-to-bottom for ties. These are positions, not hardware identities. Repeat setup if the number of identical displays changes.
- `make setup` suggests pairs sharing a horizontal or vertical edge in macOS. Select pair numbers separated by spaces or press Enter for all. Use `r` to edit every overlap. Selecting `r 1` keeps only the first pair. Review the JSON and enter `y` to save. Enter at the confirmation prompt cancels.
- `make run ARGS=cursor.json` runs the foreground event listener. Stop with Ctrl+C. `make poll` is an explicit alternative using position samples at 120 Hz. Polling cannot detect continued pressure at a stationary boundary, skips dragging and may pause briefly after warps.
- `make check` prints simulated crossings for the default profile without moving the mouse. The foreground runner validates every pair at startup. If a display disconnects, remaining valid pairs keep working. After display changes the app waits 350 ms and reads the geometry again. It retries listener timeouts at most three times in 30 seconds.

## JSON reference

Each link describes a pair of displays in their physical order. Optional `leftPercent` and `rightPercent` arrays give the top and bottom of the shared physical interval in percent from the top of each screen. Both default to `[0, 100]`. Use JSON numbers with a decimal point, without quotes or a percent sign. Calibration rounds new measurements to three decimal places. Manually entered numbers such as `40.43127` are accepted at floating-point precision and retained when you save transition changes. Endpoints must be increasing, within 0–100 and map to distinct screen coordinates. The same two intervals apply in both directions to prevent cumulative vertical drift.

```json
{
  "links": [
    {
      "left": "Laptop",
      "right": "Main Display",
      "leftPercent": [0, 100],
      "rightPercent": [50, 100]
    },
    {
      "left": "Main Display",
      "right": "Portrait Display",
      "rightPercent": [2, 99]
    }
  ]
}
```

For a one-way crossing from Laptop to Main Display, add `"direction": "forward"` to the first link. For Main Display to Laptop only, use `"direction": "reverse"`. Keep the display names and their ranges in place.

| Direction | Side by side | Stacked |
|---|---|---|
| `both` or omitted | ↔ | ↕ |
| `forward` | Left → right | Top → bottom |
| `reverse` | Right → left | Bottom → top |
| `off` | Block both ways | Block both ways |

These are example measurements. Several neighbors can share one side. The optional `direction` field accepts `both` (default), `off`, `forward` and `reverse`. Forward means left to right, or top to bottom with `"stacked": true`. In a stacked pair, `left` names the upper display, `right` the lower one, and percentages refer to width from the left. Old two-screen profiles work unchanged. A missing pair is unmanaged, whereas an explicit `off` pair is blocked.

## Verification

`make test` checks geometry, repeated round trips, display changes, left drags, identical display names, automatic profile switching across lid changes and restarts, calibration, undo, validation and backup behavior. To check the physical result, move slowly and quickly in both directions at several heights, then drag a window across each edge. Check that repeated horizontal crossings stay level. Physical alignment and comfort require manual verification.

## Design notes

The passive session listener observes motion and drag events. It posts one tagged move or left drag with local suppression set to zero and ignores its own events. It never synthesizes button presses or releases. When macOS clips the cursor, an outward movement can still trigger the crossing.

[MousePortal v1.1.1](https://github.com/ai-eks/MousePortal/tree/v1.1.1) was reviewed for comparison, including [edge handling](https://github.com/ai-eks/MousePortal/pull/9), [layout transitions](https://github.com/ai-eks/MousePortal/pull/8) and [shifted arrangements](https://github.com/ai-eks/MousePortal/pull/11). Fluent Cursor has its own implementation and includes no MousePortal code.

## Release checklist

1. Check the latest **Mac checks** result on `main`. Open **Actions → Prepare release → Run workflow**, select `main` and enter an unused version like `0.1.1` without a leading v.
2. The workflow tests the code, builds both architectures, checks the extracted app and creates a draft with the ZIP and SHA256SUMS attached. Open **Releases** and edit the draft.
3. Add release highlights and known limitations. Download the ZIP, verify it with `shasum -a 256 -c SHA256SUMS` in the same folder, and test the app before clicking **Publish release**. Keep the signing warning until the distribution process changes.

For a local build of the same version, use `VERSION=0.1.1 make release`. Only the manual workflow creates a draft on GitHub.
