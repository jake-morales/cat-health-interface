# CHI for iOS (SwiftUI)

Native SwiftUI iOS client. No dependencies: open the project and run.

- Requires Xcode 16 or later (the project uses folder-synced groups: new files under `CHI/` are picked up automatically). Targets iOS 17+.
- Signing: automatic, team `9VK2PHF5MP`, bundle ID `com.jakemorales.cat-health-interface` (the same ID the old Expo build used, so it replaces that app on your phone).

## Run on your iPhone

1. Open the project:
   ```bash
   open frontend-ios/CHI.xcodeproj
   ```
2. Connect the iPhone with a cable (after the first run you can use Wi-Fi: Window → Devices and Simulators → "Connect via network"). Unlock it and tap **Trust** if asked.
3. If the phone has never been used for development: on the phone, **Settings → Privacy & Security → Developer Mode → On**, then restart it.
4. In Xcode's toolbar pick your iPhone as the run destination, then press **⌘R**.
5. If the app won't open with an "Untrusted Developer" message: on the phone, **Settings → General → VPN & Device Management**, tap your developer certificate and trust it.

If Xcode reports a signing error, open the **CHI** target → **Signing & Capabilities** and check that your team is selected.

## Simulator

Pick an iPhone simulator (e.g. iPhone 15 Pro) as the destination and press ⌘R, or from the command line:

```bash
xcodebuild -project frontend-ios/CHI.xcodeproj -scheme CHI -destination 'platform=iOS Simulator,name=iPhone 15 Pro' build
```

## Backend

The app talks to `https://api.mychi.online` by default. To use another server (e.g. the home server or a dev backend), open **Server** on the login screen, choose **Dev** and enter its address, such as `http://192.168.1.20:8000`. Production and Dev each remember their own address, so you can switch between them without retyping. Plain http is allowed for local-network addresses only; the first connection asks for Local Network permission. In the simulator, `http://localhost:8000` reaches a backend running on this Mac.

To reach a dev backend from your phone over Tailscale, see [Serve over Tailscale](../backend/README.md#serve-over-tailscale).

## Password autofill

Password managers (iCloud Keychain, LastPass, etc.) suggest logins saved for `https://api.mychi.online`. This needs the Associated Domains entry in `CHI/CHI.entitlements` and the backend's `/.well-known/apple-app-site-association`. iOS gets that file through Apple's CDN when the app is installed, so deploy the backend first, then reinstall the app. Changes to the file can take up to a day or so to reach the CDN. The link belongs to the app, not the server address in use, so the same login is suggested when the app points at another server.

## Layout

- `CHI/Core/` — `APIClient` (all backend calls, 401 → sign out), `Session` (token in the Keychain, server URL), `CatStore` (cats + selected cat), models.
- `CHI/Views/` — Login/sign-up, Poops (log, edit, delete, hardness breakdown, notes, up to 5 photos per log), Vomits (log, edit, delete, notes, up to 5 photos per log, "No vomit today" and a month calendar), Meds (type in what the cat takes and its dosage in mg, and a month calendar with a checklist per day to log, edit and delete doses), Cats (add/edit/delete, profile photo, shared management: Managed by, invites, and answering received invites; see `docs/shared-cats.md`), Settings (log out). `SharingViews.swift` holds the sharing UI, and `LogEditorSections.swift` the notes and photos sections shared by the log editors (doses have no photos).

Picking a profile photo opens a crop screen (`PhotoCropView.swift`: drag, pinch, double-tap) to choose the square area shown in the circular avatar; **Adjust** in the cat editor reopens it for the current photo. The whole photo is uploaded and the area is saved next to it. Photos without a saved area show their centre.
