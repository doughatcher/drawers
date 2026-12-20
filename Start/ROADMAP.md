# Drawers roadmap

The next milestone is a parking reminder that works reliably with a locked phone. A reminder can suggest a lock. Only a deliberate response can send a command.

## What works today

| Surface | Available | Remaining check |
| --- | --- | --- |
| iPhone 0.6.1 | Favorites, Dot, Codex, Tucson, Living Room and Front Door. The parking action asks for an accurate position and schedules one local exit reminder. | Test each disconnect trigger separately. Verify permissions and timing once outdoors. |
| Apple Watch 0.6.1 | A complication opens seven buttons. Music opens Now Playing. The car and room cards use the home connection. A timed lock prompt has one action. | Confirm the new black background on the face. Check haptics, notification routing, Double Tap and which device receives the response. |
| Mac 1.8 | Controls opens first in the Shortcuts tab. All Shortcuts retains grouping, room assignments, pins and search. Dot and Codex have separate launch buttons. | Confirm focus with the real ChatGPT window. Front Door opens Apple Home on Mac. |
| Apple TV 0.3 | Top Shelf, local input controls, vehicle requests and Apple Home lock review. A two-minute Nest preview is available after linking. | Authorize Google Nest inside Home Assistant. Test an outdoor camera preview and verify that leaving the screen stops it. |

## Watch-only use

The simulator scheduled a parking alert from the Watch while the home connection was offline. Crossing the simulated boundary left the alert pending during the short test. Real delivery remains unverified. The Watch does not receive a disconnect trigger from a phone left at home.

- Make Parked here directly reachable on the offline car card. Test an optional Watch complication or Siri action that marks the current spot with one gesture.
- For automatic reminders without the iPhone, measure the delay between parking and the vehicle reporting engine off and doors unlocked. If reliable, evaluate a Watch push from the home service. This could prompt another driver’s trip, so keep it opt-in and require a fresh check and an explicit response. It would indicate vehicle state, not distance walked.
- Verify secure access from the Watch away from home before enabling any remote lock request. The current bridge remains local.

## Next parking checks

1. With the Tucson safely parked, disconnect from CarPlay and Bluetooth within three minutes. Confirm a single reminder and the correct start point. Repeat with Bluetooth alone as a passenger. If the iPhone never connects it will receive no event.
2. Start with the phone unlocked, then repeat while locked. The current action opens Drawers and requires local authentication. A delayed unlock can mark the wrong place. Evaluate a background action that accepts a fresh position from Shortcuts, with a separate permission check and no continuous tracking.
3. Walk beyond the 125 m boundary with a locked iPhone and an unlocked Watch. Check alert routing and haptics. Leave the alert untouched for two minutes. Verify expired actions are rejected and reopening Drawers clears old alerts. Check this with Focus on and off.
4. Use a test service to verify the first action and Double Tap, including delayed, duplicated and mirrored responses. Both devices must agree which one owns a single-use request. Test a lost connection before and after submission. Never retry an uncertain command automatically.
5. Validate the route home over cellular before relying on the action away from home. Keep the bridge private. If remote control is unavailable, show a clear status and retain a manual way to check the car.
6. Explore optional vehicle-reported parking only with explicit consent, freshness checks and a clear retention limit. A disconnect alone cannot establish which person is driving or whether someone is still in the car.

## Face and controls

- Test the Music hint and next-event time across full-color and tinted faces. Check event changes and revoked permissions. Explore a supported way to refresh music state when Drawers is closed.
- Keep the Watch launcher within a single glance. Allow a small number of presets and preserve the same names and symbols across screens.
- Verify room lighting routes individually before adding them to the TV. Keep phone-only shortcuts clearly labeled. Choose a controlled review route for any new desktop actions.
- Keep the menu file limited to validated action identifiers. Test undo and last-good recovery with a malformed or missing menu. Keep live state, secrets and executable commands off shared storage.
- Before a wider release, make household settings configurable, review permissions and privacy disclosures for each platform, and test installation without any home configuration.
