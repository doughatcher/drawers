# Drawers for iPhone, iPad, Apple Watch and Apple TV

Open Drawers on Apple TV and use the Siri Remote. The reference configuration talks to a local Express service on your network. Vehicle, input, power and front door changes require a second selection within 30 seconds. **Cancel** has initial focus. No phone or Mac needs to relay a button press.

## Before you start

These are source previews. Use the simulator first. The examples refer to a Tucson, a living room TV and a front door. Configure your own shortcuts and hardware before trying real actions. The TV example uses a private network service. The iPhone and iPad can also review local Apple Shortcuts without that service.

## From the Home Screen

Keep Drawers in the top row. Highlight it, then press **Up** to choose **Front Door**, **Tucson**, **Living Room** or **Tic-tac-toe**. Each card opens a screen or focuses a control. The cards contain static illustrations. They never show a camera frame or lock state, start a stream or send a device command.

## Front Door

Open **Front Door** from the Home Screen or **At Home** inside Drawers. On first use, allow Apple Home access on the TV. The lock panel looks for SwitchBot Lock Vision in Entrance in My Home. It can operate independently of the bridge. If the lock is missing, unreachable, ambiguous or unavailable for control, check its name and permissions in Apple Home.

Choose **Lock…** or **Unlock…** and review the front door prompt. Drawers checks the lock again before sending the change, then asks Apple Home for the result. If the state changes during review, start again. Anyone with the remote can attempt a confirmed action with the access granted to this TV. **Cancel** protects against accidental presses. It does not authenticate the person holding the remote.

For the Google Nest doorbell, first [link Google Nest in Home Assistant](https://www.home-assistant.io/integrations/nest/). Use the Google account that owns the doorbell. New [Device Access registrations](https://developers.google.com/nest/device-access/get-started) require a one-time US$5 fee. Enter the OAuth credentials in Home Assistant only. Enable exactly one Nest doorbell camera and verify it in Home Assistant.

Select **Watch** to start a silent preview. Drawers displays a sequence of images for up to two minutes. Older models may update more slowly. **Stop video** or leaving the screen clears the preview. The relay releases its last frame after about four seconds without a viewer. Drawers does not record footage. The Nest service needs internet access.

## Living Room

| Select | What happens |
| --- | --- |
| Steam | The desktop attempts to pause Apple TV, then selects HDMI 2 on the TCL. |
| Switch | The desktop attempts to pause Apple TV, then selects HDMI 3. |
| TV off | The desktop attempts to pause playback, then asks the TCL to turn off if it is on. |
| Status | Checks Bluelink for its latest stored reading, at most once every 30 seconds. It does not force the car to wake up. |
| Warm or Cool | Requests five minutes of climate control at 74°F or 68°F, respectively. |
| Stop | Requests that the current climate session stop. |
| Lock on the Tucson card | Requests vehicle locking. Vehicle unlock and location are unavailable. |
| Tic-tac-toe | Use the remote for both players or scan the game code on the same network to play O in a browser. |

Climate can start the engine. **Use it only with the vehicle outdoors and safe to start.** Never use it in a garage. See the [CDC guidance on carbon monoxide](https://www.cdc.gov/carbon-monoxide/about/index.html).

While the Tucson request is pending, use other controls or come back to the drawer. The bridge checks Bluelink before sending and tracks the request for the TV even if you leave. Only a newer reading can verify a change. If the connection drops or a reading is stale, check **Status** and the vehicle before trying again. Drawers never automatically repeats a vehicle command.

The desktop needs its user service running for the input buttons. Its scripts use the existing Apple TV and TCL pairings. If the desktop disconnects, the buttons disappear on refresh. A successful receipt means the desktop script returned successfully. Check the display before retrying.

Toggle Displays was intentionally excluded because the existing shortcut also reboots the desktop. Desktop Mode, lighting and direct engine start have no active TV routes. The phone and Watch keep their existing workflows.

## Edit the menu

On the configured Mac, open **iCloud Drive → Drawers → Living Room.json**. The file is small enough to edit by hand or with an agent. This example moves Switch to the left.

```json
{
  "version": 1,
  "title": "Drawers",
  "car": ["warm", "cool", "stop", "lock"],
  "groups": [
    {"title":"Living Room", "items":["nintendo","steam","tvOff"]},
    {"title":"Together", "items":["game","refresh"]}
  ]
}
```

Use each action once and keep `refresh`. Drawers adds **Front Door** locally and labels the default **Together** group **At Home**. The four Home Screen cards are built into the app. The optional `hdmi1` selects the Apple TV input. The publisher accepts up to eight groups, six items per group, 22 UTF-16 units per title and 1,024 bytes per file. Short titles and groups of two or three look best. You can hide a published item by omitting it. Adding a name cannot grant access or install a new device integration. Never put secrets, URLs or commands in the file.

Double-click **Watch Layout.command** on the configured Mac and leave its Terminal window open to publish edits as you work. Press Control-C to stop. Double-click **Publish Layout.command** to send just one update. The optional login agent uses launchd and requires iCloud Drive and Local Network access. The Mac must be awake and connected to home to send new revisions. The active TV checks for updates about every five seconds while the drawer is idle. Close a game or review sheet to see changes.

The bridge retains up to 20 valid revisions. A broken or missing file leaves the last published layout in place. Undo and restore both replace the local file. Save a copy first if you want to preserve an unfinished edit. Run one of these commands in Terminal.

```sh
publisher="$HOME/Library/Application Support/Drawers/Publisher/DrawersPublisher"
"$publisher" --check       # Validate without publishing
"$publisher" --publish     # Send the current layout
"$publisher" --restore     # Recover the current saved layout from the bridge
"$publisher" --undo        # Republish the preceding revision
```

## How it works

- TV controls use SwiftUI and a pinned HTTPS connection. Apple does not list tvOS among the platforms for [WKWebView](https://developer.apple.com/documentation/webkit/wkwebview). Express provides state and actions, with a native focusable TV interface. The separate web experience is for game guests.
- The TV and publisher use different local [Keychain](https://developer.apple.com/documentation/security/keychain-services) items. The bridge stores device fingerprints with individual permissions. The publisher can edit menus and read their revisions. It cannot read vehicle status or call any controls.
- A Home Assistant component serves status and four fixed operations over a private Unix socket. Home Assistant keeps its own authentication. Its general API token is never sent to Drawers.
- The desktop makes an outbound TLS connection. Its user service accepts only named input and power operations. It has no inbound network listener or general shell interface. The pause is best effort, matching the original shortcut. Existing Bazzite scripts stay under the desktop account.
- Game invitations expire after two hours, on New game or when the bridge restarts. The separate guest page uses HTTP on the private LAN and carries no home credentials. Anyone with that invitation on the LAN can play O. Keep the guest port private and use it only on a trusted network. Board state lives in memory on the bridge.

## Other screens

**iPhone and iPad** shows favorites and the Tucson side by side when open. Tap the car in the narrower layout. Allow Local Network access. On the home network, the four Tucson actions use the bridge directly. Tap the update time to check status. **Front Door** opens the Apple Home lock and Nest controls. **Living Room** shows the available TV inputs and power. Vehicle and TV actions open a review first. The Find action, lighting and desktop shortcuts still open Apple Shortcuts after confirmation. With no connection to the bridge the car panel offers the original shortcuts. Drawers never resends an unsuccessful direct request through Shortcuts.

For a Dock entry on iPhone, turn the Show Start Drawer action into a shortcut and [add it to the Home Screen](https://support.apple.com/guide/shortcuts/apd735880972/ios). This compact panel keeps the original named shortcuts.

**Apple Watch** opens a seven-button launcher. Tap the blue car for the Tucson or the pink note for Now Playing. The teal lock opens a review when connected. Turn the Crown to move through cards. If the Watch cannot reach the bridge, named shortcuts use Handoff to open a review on the iPhone. At home, tap the Tucson illustration for status or a parking reminder.

**Watch face**. Touch and hold a compatible face, tap Edit, go to Complications, select the Music slot and choose Drawers. Tapping Drawers opens the launcher. To opt into a playback hint, open the info button in Drawers on the iPhone and enable Show recent Music playback. While Drawers is open, it can send a three-minute hint from the system Music player. No track information is sent. For the next scheduled event time, use Living Room → Time on face on the Watch and allow Calendar access. Only the time appears. The Drawers mark is the default. Actual timing and tint depend on [WidgetKit updates](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date) and the face.

**Mac**. Enable Show Shortcuts tab and open Shortcuts. Controls offers the same vehicle and TV actions, a link to Apple Home, the Nest preview and quick launch for Dot, Codex, Music and Desktop. Choose All Shortcuts for the library. Dot and Codex also appear on the iPhone, with browser fallback if an app link is unavailable.

## Walk-away reminders

1. At the vehicle, open the Tucson card on the iPhone and choose **Remind me when I walk away**. Allow notifications and precise location while using Drawers. Cancel a practice reminder before setting up the real one.
2. In iOS 27 Shortcuts, open Apps → Drawers. Long-press **Parked Tucson**, choose **New Shortcut**, then **Edit → Automation**. Choose Bluetooth. Tap Any Device and select only the Tucson. Tap Connected and change it to Disconnected. Expand the blue arrow. Turn on Automation and turn off Confirm Before Run if you want immediate triggering.
3. Repeat with **CarPlay → Disconnects** as a separate trigger. Both shortcuts must run only **Remind Me When I Leave the Tucson**. Check both switches in Automation. The [Shortcuts settings](https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/ios) cannot override the current action’s foreground authentication requirement. Unlock promptly if asked, while still by the car.
4. When carrying only the Watch, tap **Drawers → Living Room → Status → Parked here**. This works from the offline status page. The Watch requests its own location. Use one device per stop. The three-minute duplicate filter is local to each device.

The device that sets the reminder uses one recent position, accepts an accuracy estimate of 65 m or better, and registers a [one-time exit alert](https://developer.apple.com/documentation/usernotifications/unlocationnotificationtrigger) at 125 m. No coordinates go to the bridge. The system can delay delivery. The Duo must have connected to the car for the automatic route to trigger. An interrupted connection or a different CarPlay vehicle may cause a false reminder.

**Lock Tucson** is available for two minutes from delivery. You can ignore it. Mere disconnection, walking away and opening the notification send no lock request. The receiving device needs access to your paired home service to submit the lock. Verify the vehicle if delivery is uncertain. There is no automatic retry.

For mirrored alerts, check [Apple Watch notification settings](https://support.apple.com/en-gb/108369), keep the iPhone locked and wear an unlocked Watch. Haptics and Double Tap depend on system settings and notification presentation. Old alerts may remain in Notification Center even after the action expires.

The iPhone and Watch have separate local device identities. Neither one receives the other's secret. Both require a route to the home network and their own enrollment for the bridge controls. Grant Apple Home permission on each device where requested. HomeKit handles the front door independently. Connecting the Nest account in Home Assistant is a separate setup step.

## Development

The source includes the generated Xcode project. To regenerate it, run `xcodegen generate` in Start. Choose Drawers, DrawersWatch or DrawersTV and an OS 26 or newer destination. Use your own development team for signing. The TV target uses HomeKit and embeds DrawersShelf. Use `swift Artwork.swift` and `swift ShelfArtwork.swift` to regenerate the assets from the supplied artwork.

Open StartDrawer.xcodeproj in Xcode 27. Select an iPhone, iPad, Watch or Apple TV simulator. Edit the scheme, then add `-sampleHome` under Run → Arguments for the phone or watch. For TV see the fixture arguments in [RemoteTests](Tests/TV/RemoteTests.swift). For a physical install, choose your team and unique bundle identifiers for the apps and embedded extensions. Keep the Watch companion ID and Keychain groups consistent with your identifiers. Configure Apple Home and the matching accessory in Shared/EntranceModel.swift before testing with a real lock.

See [Bridge setup](Bridge/README.md) for provisioning and tests. The archive contains no household credentials or configured server address.
