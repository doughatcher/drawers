# Set up a private Drawers bridge

This is a home-specific deployment. Keep the service on the private LAN. Use a trusted administrative session to enroll devices. No public hostname, Cloudflare tunnel or phone is needed.

## Server

1. Use a private parent folder with directories named `service`, `data`, `home`, `private`, `policy`, `camera` and `status`. Copy this directory into `service`, excluding node_modules. The node process runs as 1000:1000. Grant it write access only to data and read access to the mounted configuration and sockets.
2. Supply `private/tls.pem` and `private/tls.key`. The certificate must include the LAN host in its subject alternative names. Only the public leaf certificate is copied to clients. Plan a coordinated rotation before expiry. The TV pins the exact certificate.
3. Seed `data/menu.json` with the example menu and `policy/access.json` with `{"devices":{}}` on first setup only. Keep secrets and policy outside the container image. In `service/.env` set `DRAWERS_LAN` to the private server IP and `DRAWERS_SOCKET` to the host path of the Home Assistant .drawers directory.
4. For this specific Tucson, verify all four entity IDs and the kia_uvo services in `ha/custom_components/drawers/__init__.py`. This component expects a US vehicle using Fahrenheit. Back up the configuration. Install the component under the Home Assistant configuration directory, add the top-level YAML entry `drawers:`, validate with Home Assistant's configuration check, then restart Home Assistant. Do not repeat the restart for ordinary menu changes. The component expects a container with permission to create the socket and set its owner and group.
5. From service, run `docker compose config --quiet`, `docker compose build bridge`, then `docker compose up -d bridge`. Check the running container image and service logs. Only the private LAN should reach 8443 for HTTPS and 8481 for the optional unencrypted game guest. The separate history reader is optional, read-only and unused by the live integration.
6. To add a fixed lighting route, configure a trusted HTTPS endpoint in the operator-only private/connections.json file, keyed by `lights` or `sleep`. Each entry specifies `url`, `token` and a fixed JSON `body`. The bridge will not follow redirects. Recreate the bridge after editing these routes. Grant that action to the intended device and add the ID to an appropriate menu group. No Google Assistant or lighting route is bundled.

## Optional entrance controls

**Lock.** DrawersTV uses Apple Home directly. Match the exact home, room and accessory in `Shared/EntranceModel.swift` before signing a build for a different home. The TV must have HomeKit permission. A confirmation is required and the lock is read again before each write. Anyone using this TV can attempt a confirmed change. The lock is independent of the bridge policy, so revoke Drawers’ access in Apple Home to disable it. No URL, menu file or Top Shelf card can authorize a write.

**Doorbell.** The camera uses a dedicated Home Assistant adapter and an isolated video process. The bridge only accepts a fixed doorbell request from an enrolled viewer. The video process has no published ports and receives frames or WebRTC signaling over a Unix socket. The bridge receives JPEG images over another local socket. Keep Google credentials inside Home Assistant.

1. Follow [Home Assistant’s Nest instructions](https://www.home-assistant.io/integrations/nest/) to set up Google Cloud, OAuth, [Device Access](https://developers.google.com/nest/device-access/get-started) and Pub/Sub. Complete consent with the household account. Enable only the intended Nest doorbell camera. The adapter fails closed when zero or multiple enabled Nest doorbells match. It checks the Nest platform and the Doorbell model. Verify the camera in Home Assistant.
2. The adapter may be installed before linking Google. Back up the configuration and copy `ha/custom_components/drawers_nest` to `custom_components` in the Home Assistant configuration directory. Add a top-level `drawers_nest:` entry. Run the isolated tests, validate with Home Assistant’s configuration check, then restart Home Assistant once. Check for `.drawers-nest/signaling.sock` owned by root with group 1000 and mode 0660. This component uses the installed Home Assistant camera interfaces. Repeat the isolated tests when upgrading Home Assistant.
3. In `service/.env` set `DRAWERS_NEST` to the absolute host path of the dedicated `.drawers-nest` directory. Set the separate `../camera` directory to owner 1000:1000 and mode 0700. From `service` run the commands below. Keep both Compose files in subsequent deployments.

```sh
docker compose -f compose.yaml -f camera.yaml config --quiet
docker compose -f compose.yaml -f camera.yaml build doorbell
docker compose -f compose.yaml -f camera.yaml up -d --no-deps doorbell
```

4. Verify `../camera/video.sock` exists and add `doorbell` to the intended TV’s complete grants. Removing this grant blocks further frames. The TV requests a silent preview for up to two minutes per viewing. The relay discards audio and closes the session after about four idle seconds. No video files or camera URLs are written by Drawers. Do not enable verbose WebRTC logging on live devices.

## Device enrollment

The server stores a SHA-256 fingerprint of each random device credential. A fingerprint is not a bearer token. Verify which physical device it belongs to before registering it. From the server's service folder, pass the full 64-character fingerprint as standard input to `python3 -B authorize.py` with one of the following argument sets.

| Client | Arguments |
| --- | --- |
| Household TV | `refresh game warm cool stop lock steam nintendo tvOff hdmi1` |
| Household TV with Nest | `refresh game warm cool stop lock steam nintendo tvOff hdmi1 doorbell` |
| Mac controls, iPhone, iPad or Watch | `refresh warm cool stop lock steam nintendo tvOff doorbell` |
| Test TV | `refresh game` |
| Desktop receiver | `inputWorker` |
| Mac layout publisher | `publish` |
| Remove a device | `revoke` |

Device policy is reloaded on each request. To change access, repeat enrollment for the same fingerprint with the complete new set of permissions.

**Apple TV** — Supply the private host in the `DRAWERS_HOST` build setting and the public leaf certificate in single-line base64 DER in `DRAWERS_ANCHOR`. Install and launch the signed DrawersTV target. Allow local network access. From the paired developer Mac, copy `Library/Caches/drawers-id.txt` from the app data container via devicectl. Verify the prefix against the TV when pairing. The file `Library/Caches/drawers-state.txt` reports connectivity and tile IDs without the credential or vehicle values.

**iPhone, iPad and Watch** — Build with the same host and certificate settings as Apple TV. Both targets use HomeKit. Register both physical devices for development signing. The iOS target embeds a Watch app that also runs independently. Launch each app on the paired device and enroll its own fingerprint from `Library/Caches/drawers-id.txt`. The iPhone can also receive the paired Watch's fingerprint in `drawers-watch-id.txt` through WatchConnectivity. Verify it against the intended Watch before enrollment. The iPhone reports `installed`, `paired` or `missing` in `drawers-watch-status.txt`. Never grant the same bearer credential to multiple devices. Revoke lost or replaced devices individually. Simulators support the debug-only `-sampleHome` argument for inert previews and `-offline` for shortcut tests.

**Desktop** — On the desktop user account, install desktop.py and server-public.pem in `~/.local/share/drawers`. Add `host.env` containing `DRAWERS_HOST` set to the server IP. Run `python3 -I -B desktop.py --check` followed by `python3 -I -B desktop.py --enroll`. Register the fingerprint as inputWorker, install drawers-inputs.service under the user systemd configuration, then run `systemctl --user daemon-reload` and `systemctl --user enable --now drawers-inputs.service`. The user must already have uv, cached script dependencies, adb, the correctly paired Apple TV and TCL, and the three TV scripts at the paths listed in desktop.py. Those private scripts are not redistributed. Verify your own input mapping. To disable the receiver use `systemctl --user disable --now drawers-inputs.service` and revoke the fingerprint.

**Mac** — From Start, compile and sign the publisher with your own code signing identity. Keep the identity stable to preserve Keychain access. Use the public DER certificate. Setup creates a user LaunchAgent and seeds the iCloud Drive file only if absent.

```sh
xcrun swiftc -parse-as-library -O Publisher/Publish.swift TV/HomeTrust.swift -o DrawersPublisher
codesign --force --sign "$SIGNING_IDENTITY" --identifier ltd.hatcher.drawers.publisher DrawersPublisher
python3 Publisher/setup.py ./DrawersPublisher server.der "$DRAWERS_HOST"
```

Register the displayed publisher fingerprint before loading the agent. Then run the following.

```sh
"$HOME/Library/Application Support/Drawers/Publisher/DrawersPublisher" --publish
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/ltd.hatcher.drawers.publisher.plist"
```

Allow iCloud Drive and Local Network access for the publisher if macOS prompts. Check the job with `launchctl print "gui/$(id -u)/ltd.hatcher.drawers.publisher"`. If the job cannot access the layout or home network, use Publish Layout.command while logged in. To disable the watcher, boot out the job, move its plist outside LaunchAgents, then revoke the publisher fingerprint. The TV keeps its last published revision.

**Mac Controls** — The app shares only the server address and public certificate with the publisher. If you only need the controls, create `~/Library/Application Support/Drawers/Publisher` with `server.der` and `config.json` containing `{"host":"YOUR_PRIVATE_IP"}`. Run `/Applications/Drawers.app/Contents/MacOS/Drawers --check-home` to create a separate identity. Enroll the fingerprint from `~/Library/Caches/ltd.hatcher.Drawers/drawers-id.txt` with just the desired control grants, then run the check again. Do not use the publisher grant for the app.

## Verification

- From Bridge, use Node 22 or newer and run `npm ci --ignore-scripts`, `npm test` and `python3 -B test/test_inputs.py`. Input tests substitute a recorder for every subprocess.
- Run `ha/test_drawers.py` inside an isolated Home Assistant image, with ha mounted as the working directory, networking disabled and no real configuration mounted. It supplies mock services for all four operations.
- Likewise, run `ha/test_nest.py` against the Home Assistant image. For generated H.264 video and expiry testing, run `docker run --rm --cap-drop=ALL --read-only --tmpfs /tmp:rw,noexec,nosuid,size=10m --security-opt no-new-privileges:true -v "$PWD/camera:/test:ro" -w /test drawers-doorbell:local python -B test_camera.py` from Bridge. The test peers exchange synthetic video locally and have no connection to the household camera.
- In the tvOS simulator, run the RemoteTests review tests. They use a debug-only fixture, and cancel without confirmation. The optional live game test requires an enrolled game-only simulator, an empty game and the test runner environment variable `DRAWERS_TEST_LIVE=1`. It makes a move on the shared board.
- In production, read `GET /v1/drawer` or request a preview by posting only an ID to `/v1/action`. Returning the one-use confirmation in a second request within 30 seconds will send a real command. Never do that as a connectivity check.
