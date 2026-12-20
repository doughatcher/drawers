<p align="center"><img src="docs/assets/drawers.png" width="112" height="112" alt=""></p>

<h1 align="center">Drawers</h1>

<p align="center">A familiar set of controls for Mac, iPhone, iPad, Apple Watch and Apple TV.<br>
<a href="https://drawers.doughatcher.com/">Homepage</a> ·
<a href="https://drawers.doughatcher.com/tour/">Watch the tour</a> ·
<a href="https://drawers.doughatcher.com/guide/">Guide</a> ·
<a href="https://github.com/doughatcher/drawers/releases">Releases</a> ·
<a href="https://github.com/doughatcher/drawers/issues">Support</a> ·
<a href="https://drawers.doughatcher.com/privacy/">Privacy</a></p>

[![Drawers on Mac, iPhone, iPad and Apple Watch. Watch the narrated tour of all five screens.](docs/assets/social.png)](https://drawers.doughatcher.com/tour/)

## Getting started

On Mac, Drawers brings your favorite app, a persistent terminal and Apple Shortcuts down from the menu bar. The direct build requires an Apple silicon Mac running macOS 27 or later. [Download Drawers 1.8.0](https://github.com/doughatcher/drawers/releases/download/v1.8.0/Drawers-1.8.0-mac-arm64.zip), unzip it, and drag Drawers into Applications. Press **Control–Space** to open the drawer. **Control–Shift–Space** switches between your app and a built-in terminal.

The first tab controls an existing app window using Accessibility. Hiding that tab hides all windows of that app. The optional icon feature changes macOS settings that persist outside Drawers. Read [recovery instructions](#hide-menu-bar-icons) before uninstalling. The terminal runs commands with your local user permissions.

## One set of controls, five screens

| Platform | Try it | Availability |
| --- | --- | --- |
| Mac | Drop down Codex, split a terminal, or open your pinned shortcuts. | Apple silicon, macOS 27+. [Get the Mac release](https://github.com/doughatcher/drawers/releases/tag/v1.8.0). |
| iPhone and iPad | Launch a favorite app or review a shortcut in a compact panel. Open the full app for side-by-side controls on wider screens. | iOS and iPadOS 26+. Build the Drawers scheme. |
| Apple Watch | Open the launcher from a complication, control music or mark a parking spot. | watchOS 26+. Build DrawersWatch. |
| Apple TV | Pick a Top Shelf card, change inputs or review a vehicle action with the remote. | tvOS 26+. Build DrawersTV. |

The companion apps are developer previews. [Build them in Xcode](Start/README.md#development) or [try a simulator with sample data](Start/Bridge/README.md#verification). The optional [private bridge](Start/Bridge/README.md) maps a small set of actions to your own equipment. The illustrated Tucson is a reference setup. Adapt the entity IDs, accessory names and service calls before pairing. No household credentials are included.

## Window tabs

Open Drawers from Applications. A light click anywhere on its menu bar button reveals or hides your chosen icons. Force Click on a supported trackpad or Option-click to toggle the app drawer. Right-click and choose **Show Drawer Tabs** for the app picker. Click the bottom tabs to switch between your first app and Terminal.

The first tab defaults to Codex. If you use Codex inside ChatGPT, choose a local chat first. The first tab menu also offers Claude, OpenCode and Choose Application. If Claude is missing, Get Claude opens its download page.

**Terminal** opens a shell inside Drawers. It starts your account’s login shell in your home folder. Switching tabs or hiding the drawer keeps the shell, its scrollback and running programs alive. Command-C copies selected text, Command-V pastes and Control-C interrupts the foreground command. Type `exit` to end the current shell. Closing or exiting the last visible shell leaves the drawer open with a fresh prompt. Use Control–Space to put it away. A shell that exits while hidden stays closed until you reopen Terminal. Quitting Drawers ends all embedded sessions. Existing Apple Terminal windows are independent.

| Shortcut | Action |
| --- | --- |
| Control–Space | Toggle the active drawer |
| Control–Shift–Space | Cycle through the enabled tabs |
| Control–Option–T | Bring up Codex and request its integrated terminal |
| Control–grave in Codex | Open the built-in terminal directly |
| Option-click the chevron | Toggle the active drawer |
| Right-click the menu bar button | Open controls, restore window size, or quit |

In **Drawers Settings**, click the shortcut on the right and press a new combination including Control, Option or Command. Escape cancels. Use the menu beside a shortcut to turn it off or restore the default. The original Control–Option–grave combination is also available for Toggle drawer.

If macOS asks for Accessibility, allow Drawers to control **ChatGPT** and any other app you select for the first tab. The embedded shell works without Accessibility access. With app-specific access, macOS may ask for approval the first time you use each app. You can review access in System Settings → Privacy & Security → Accessibility. The status in Drawers reports general Accessibility availability. Permission to control one app does not imply permission to control another.

## Apple Shortcuts

Enable **Drawers Settings → Show Shortcuts tab**. Open the drawer and click **Shortcuts** beside Terminal. Control–Shift–Space cycles through all enabled tabs. Turning off Shortcuts leaves your pins in place and restores the two-tab layout.

Drawers 1.8 opens **Controls** first. A paired Mac can show the latest available Tucson reading, review climate and lock requests, switch inputs and open a doorbell preview. Front Door opens Apple Home on the Mac. Quick Launch includes Dot, a new Codex session, Music and Desktop. See [home service setup](Start/README.md) and [the roadmap](Start/ROADMAP.md).

Choose **All Shortcuts** to search by name across your library. Click a tile to run it. Use its **…** menu or right-click to pin it or choose **Move to**. Choose **Automatic** to follow the folder and name again. Pins stay at the top of All Shortcuts.

Drawers reads your Car, Tucson, Desktop and lighting folders. Lighting actions with a room name appear under that room and in **All lights**. A Tucson folder gets a Hampton Grey illustration. The illustration in All Shortcuts is decorative. Status in Controls comes from a paired home service.

Use **+** beside Groups or Lighting to create a group or room. Use **+** beside its title to move shortcuts into it. Right-click a group you created to rename or remove it. Removing a group restores automatic sorting and keeps its shortcuts. In narrow drawers use the sidebar button to switch groups and add new ones.

**Open Shortcuts** takes you to Apple’s editor. The refresh button reloads your list. The library also refreshes when you return to the tab. Switching tabs keeps your terminal sessions alive.

Drawers uses the local `shortcuts` command and runs the shortcut by identifier. Pins, custom groups, room names, assignments by identifier and your last group selection are stored on this Mac. Moving a shortcut in Drawers leaves Apple’s folders unchanged. A shortcut can request permissions, open another app or perform an action on a connected device. Drawers shows the command’s completion status. Check the destination app when you need to confirm a device actually changed state.

## Terminal tabs and splits

Click **Terminal** along the bottom to expand its glass pill. Click the label again to collapse or reopen the tab browser. Use **+** for a new shell tab. Each tab remembers its own panes, divider positions and keyboard focus. When the tab list fills up, use the down arrow to choose from all open tabs.

Click a pane to focus it. The two split buttons beside **+** open a shell to the right or below the focused pane. You can split again in either direction and drag dividers. A split button dims when its pane is too small. The **×** inside the selected tab closes that tab. When there are multiple panes, the **×** at the far right closes just the focused pane.

| In Terminal | Action |
| --- | --- |
| ⌘T | New terminal tab |
| ⌘D | Split right |
| ⇧⌘D | Split below |
| ⌘[ or ⌘] | Previous or next pane |
| ⌃Tab or ⇧⌃Tab | Next or previous terminal tab |
| ⌘1 through ⌘9 | Select a tab by position |
| ⌘W | Close the focused pane |
| ⇧⌘W | Close the entire terminal tab |

Right-click a pane for **Copy**, **Paste**, **Select All**, **Find** (⌘F), **Clear Scrollback** (⌘K), tabs, splits and closing. Option-right-click passes the secondary button to apps that track the mouse.

Drop local images, files or folders onto a pane to insert their shell-quoted paths. Press Return when ready. Paste also accepts copied files. Pixel-only PNG or TIFF images are written to a private temporary folder as PNGs. Drawers removes those copies on normal quit. Original files stay where they are. Your command or terminal program decides how to use a path. A shell on a remote machine won't see the local file automatically.

Each new tab starts in your home folder. A split inherits the working directory when the shell reports a local directory, otherwise it starts in your home folder too. The drawer asks before closing a whole tab with several panes or a pane with a detected foreground job.

## Appearance and motion

The drawer uses 75% of the usable screen under the pointer by default. Drag the bottom edge to resize it from 35% to 100%. Your choice carries over to all enabled tabs. Drag the left or right rim to adjust the margins equally. Double-click either rim to return to full width. An app’s own minimum size may limit resizing. You can also adjust the height in settings. From 1.5.3, the frost extends across the full width behind the Mac menu bar while the drawer is open. The body keeps your chosen side margins. Menus and status items remain clickable. Live blur follows changing wallpaper and the native menu appearance sets the tab contrast, including when Shuffle reuses a wallpaper path. A display without a matching menu button can use a local wallpaper thumbnail for contrast. The tint fades toward the rounded lower corners. The full backdrop blur continues behind the tabs so wallpaper colors show through with soft edges. The active tab uses a Liquid Glass highlight that slides between the labels. The shell has its own dark translucent background. The frame leaves the chat and terminal text clear. macOS Reduce Transparency switches the tint to a solid fill.

**Glass reveal** slides the terminal surface, frame and tab controls together. Codex and other external apps use a darker glass reveal with a crossfade. Their windows stay at their final size between uses. **Instant** skips the transition, as does macOS Reduce Motion. An app you manually minimized may still show the Dock’s animation the first time you restore it.

**Codex slide** is optional starting in 1.5.1. Right-click the menu bar button, choose **Drawers Settings → Transition → Codex slide**, then click **Allow…** to grant Screen Recording access. Reopen Drawers if macOS asks. Open Codex, hide it with Control–Space, then press Control–Space again. The last visible chat moves with the frame and tabs until the live window is ready.

Drawers takes one still of the focused Codex window when you manually hide the drawer. It keeps the image in memory for one reopening or two minutes, whichever comes first. It never saves the still to disk or sends it anywhere. The first open, a slow capture or an ambiguous window match falls back to the regular transition. When leaving a full-screen game, Drawers skips the opening animation so the desktop transition runs on its own. Select **Glass reveal** or **Instant** to clear the image and disable the window capture.

Clicking the Dock icon for the paired window brings the frame back. Choose **Restore Window Size** from Drawers to detach it.

**Match colors along the menu bar edge** is an independent, optional setting in 1.7. With Screen Recording access, Drawers samples a two-point strip near the menu bar’s lower edge while the drawer is on screen. It keeps a gradient in memory and blends it into the frame. Turn it off to use the system glass and wallpaper tint alone.

**Cover traffic lights until hover** is on by default. When macOS reports the positions of the three window controls, a cover hides them until you move your pointer over that corner. If an app does not identify all three controls, Drawers leaves them visible. Turn the setting off to show the controls permanently.

**Window behavior.** Hiding the first tab hides the entire selected app, including its other windows, without minimizing or closing any of them. The Terminal tab uses the same frame and footer as the first tab. The drawer keeps its full size while hidden. Closing the drawer returns focus to the previous window if it is still on this desktop. After a full-screen game, Drawers hands focus to the desktop. If you switch away while the drawer is open, the frame can rejoin the app when you return. Choose **Restore Window Size** from the chevron’s context menu to leave drawer mode. Quitting Drawers restores the original frame. Full-screen windows stay untouched.

Control–Option–T is a separate shortcut for the terminal built into Codex. It uses an enabled English menu command, so it depends on ChatGPT's mode, menu and language. It never types a command into the shell.

## Hide menu bar icons

1. Right-click the chevron and select **Choose Icons**. If the file picker opens, select **group.com.apple.controlcenter.plist** in the folder shown and click Allow. This grants access to the Control Center app list.
2. Choose **Selected apps** to check individual apps by name. This works with app-specific Accessibility access. Alternatively, use **Left of chevron** and hold Command to drag icons into place while expanded. Position-based hiding depends on Drawers being able to read those apps’ icon locations.
3. Click **Save**. Click the chevron to hide or show that group. Use one icon manager at a time. A change can take a moment to appear.

Drawers changes the selected apps’ **Allow in the Menu Bar** switches. Icons owned by the same app can hide together. Apple system items are excluded. Opening Choose Icons while collapsed restores the switches before editing. If Remember hidden icons at launch is on, the last collapsed state is reapplied at startup.

**Recovery.** These switches persist in macOS. Drawers records their prior values before writing, verifies the change and restores the switches on expansion or normal quit. After a crash or force-quit, reopen Drawers to recover. If access has been revoked, reselect the file or turn the affected apps back on under System Settings → Menu Bar. To uninstall, show icons, disable Open at Login, quit Drawers, and remove it from Accessibility before deleting it.

## Development

Use Xcode with the macOS 27 SDK. Swift Package Manager fetches the pinned dependencies on the first build. Run `swift test` and `./build.sh`. The output is `.build/Drawers.app`. Set SIGN_IDENTITY to an Apple Development signing identity to keep a stable local signature. Without it, the script signs ad hoc. Changing the signing identity may require approval again. Local builds use your own signature. Public binaries are distributed through GitHub Releases.

The Mac app has no updater or inbound network listener. If configured, Controls connects to your paired home service over pinned HTTPS and stores its own device credential in Keychain. The shortcut recorder receives local key presses only while recording. The app stores choices, recovery information and any file access bookmark locally. The optional icon controls rely on an undocumented Control Center preferences format that can change in future macOS versions.

The layout and inventory code are adapted from [Hidden Bar v1.11.2](https://github.com/consolelabs/hidden/tree/af0f151cc84988b0a3606465d312b7d0ab8ce3d8). The menu bar switch and recovery code and tests are adapted from [floweredao/hidden](https://github.com/floweredao/hidden/tree/632e64e82e2f47ff7e86bb6dd9f6a468cb762e53). Their [MIT license](Resources/Hidden-Bar-LICENSE.txt) is included in the app and source.

The embedded terminal uses [SwiftTerm 1.99.6](https://github.com/migueldeicaza/SwiftTerm/tree/v1.99.6). Its [MIT license](Resources/SwiftTerm-LICENSE.txt) is included in the app and source.
