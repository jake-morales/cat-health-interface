# CHI for iOS (SwiftUI)

A native SwiftUI port of the Expo app in `frontend-mobile/`, with the same screens and behaviour:
log in or sign up, pick a cat from the sidebar, log poops and view the hardness breakdown, and manage cats in Settings.

- iOS 17+, SwiftUI with `@Observable`. There are no third-party dependencies.
- The API base URL is `APIClient.baseURL` in `CHI/Core/APIClient.swift` (default `https://mychi.online`).
- The auth token is stored in the Keychain. The user id and selected cat are stored in `UserDefaults`.
- The project uses Xcode 16 folder-synced groups. Any file added under `CHI/` is part of the app; you don't need to edit the project file.

## Running on your iPhone

1. Install **Xcode 16 or newer** from the App Store. If your phone runs iOS 26, you need Xcode 26.
2. Open `frontend-ios/CHI.xcodeproj`.
3. Select the **CHI** target, open **Signing & Capabilities**, and pick your **Team**. A free Personal Team works.
   - If Xcode says the bundle identifier is unavailable, change it to something unique, such as `com.yourname.chi`. The default, `com.jakemorales.cat-health-interface`, is the Expo app's id and may be registered to another team.
4. Connect the iPhone by USB (or the same Wi-Fi, after the first USB pairing), unlock it, and tap **Trust**.
5. On the phone, turn on **Settings → Privacy & Security → Developer Mode**. The phone restarts.
6. Choose the phone in Xcode's run destination menu and press **⌘R**.
7. With a free Personal Team, the first launch is blocked until you trust the certificate: **Settings → General → VPN & Device Management → your Apple ID → Trust**. Free-team installs expire after 7 days; run again from Xcode to refresh.

## Pointing at a local backend

Change `APIClient.baseURL` to your server's LAN address, such as `http://192.168.1.20:8000`. Plain `http` is blocked by App Transport Security, so you also need to allow it. Under the target's **Info** tab, add `App Transport Security Settings → Allow Local Networking = YES`. A device can't reach `localhost` on your Mac.
