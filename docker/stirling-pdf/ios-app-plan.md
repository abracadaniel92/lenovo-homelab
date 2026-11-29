# Stirling PDF iOS wrapper app: plan

Status: planned 2026-11-29, not built yet. To be built on the Mac with Claude
Code. This file is the full brief; nothing else from the planning chat is needed.

## Goal

A small iOS app that shows the self-hosted Stirling PDF web UI full screen,
picks the home (LAN) or away (public) address automatically, and is locked
behind Face ID. Installed through **LiveContainer** (SideStore setup), so it
uses no SideStore app slot and needs no 7-day re-sign.

All PDF processing stays on lemongrab. The app is only a browser window
locked to one site. Stirling updates on the server never need an app rebuild.

## Facts about the server side

| Item | Value |
|---|---|
| Stirling version | 3.3.0 (`stirlingtools/stirling-pdf:latest`) |
| LAN URL | `http://192.168.1.97:8095` (plain HTTP) |
| Public URL | not set up yet, will be `https://<subdomain>.gmojsoski.com` via Cloudflare tunnel + Caddy |
| Login | on (`enableLogin: true`), lockout after 5 wrong tries |
| 2FA | TOTP code exists in 3.3.0 (`MfaService`, `TotpService`); per-user setting, not yet confirmed in the UI |
| Health probe | `GET /api/v1/info/status` returns 200 without login |
| Upload limit away | Cloudflare free plan rejects request bodies over 100 MB; LAN has no limit |

## Prerequisites (on lemongrab, before the app is useful away from home)

1. Log in, enable 2FA on the account, log out and back in to confirm the code
   is asked for.
2. Add the public route: tunnel hostname in the live `~/.cloudflared/config.yml`,
   a `handle` block in the right `docker/caddy/config.d/` snippet, restart
   caddy then cloudflared, run `./scripts/verify-services.sh`. Update the
   README service table and `port-map.md`, and the "Local Only" wording in
   `docker/stirling-pdf/README.md`. Log it in `docs/reference/troubleshooting-log.md`.

The app can be built and tested on LAN only before step 2.

## Features (v1)

1. **Full-screen WKWebView** on the chosen base URL. No address bar.
2. **Home/away switch.** On launch and each time the app returns to the
   foreground: probe `http://192.168.1.97:8095/api/v1/info/status` with a
   ~1.5 s timeout. 200 means home, so use the LAN URL; anything else means
   away, so use the public URL. Show a small badge or title ("Home" / "Away")
   so it's obvious which one is in use. Pull-to-refresh or a button to re-check.
3. **Face ID lock.** `LocalAuthentication`, policy
   `.deviceOwnerAuthentication` (falls back to the device passcode). Lock on
   cold launch and when returning from background after more than ~5 min.
   Cover the web view with a blank view while locked and in the app switcher.
4. **Uploads.** `<input type=file>` works natively in WKWebView (Files,
   Photos, camera). Just verify it.
5. **Downloads.** Must be built: handle `WKDownload` (iOS 14.5+) via
   `WKNavigationDelegate` (`navigationAction.shouldPerformDownload`,
   response `canShowMIMEType == false`, `Content-Disposition: attachment`),
   save to the app's temp dir, then present `UIActivityViewController` so the
   result can go to Files or another app. Stirling's React UI may hand results
   over as `blob:` URLs: test this first, it's the riskiest part.
6. **Popups.** Implement `webView(_:createWebViewWith:...)` to load
   `target=_blank` links in the same view.

## Out of scope (decided)

- **Share extension** ("Share to Stirling" from other apps): iOS only loads
  extensions from truly installed apps; LiveContainer apps aren't, so it
  would likely not work. Use an iOS Shortcut against the Stirling API if
  that's ever wanted.
- Offline use or processing on the phone: Stirling is a Java server app.
- Push notifications, multiple servers, settings screens.

## Info.plist entries needed

- `NSAppTransportSecurity` → `NSAllowsLocalNetworking = YES` (the LAN URL is
  plain HTTP; this allows local addresses only, not all HTTP).
- `NSLocalNetworkUsageDescription` (iOS asks permission before talking to LAN IPs).
- `NSFaceIDUsageDescription`.
- `NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription` (file input from camera/photos).

## Known gotchas

- **Two logins.** Cookies are per host, so the LAN address and the public
  address each need their own login once. That's expected, not a bug.
- **Session expiry.** If Stirling's session times out, the web view just
  shows the login page again. Fine.
- **LiveContainer runs the app inside its own process.** Face ID prompts and
  the local-network permission may show LiveContainer's name/text, or may need
  LiveContainer's own plist entries. Test Face ID and the LAN probe inside
  LiveContainer early, before polishing anything.
- **Wrong network but same IP.** On a foreign network `192.168.1.97` may be
  some other device. The probe checks `/api/v1/info/status` and should also
  check the response is Stirling's JSON, not just any 200.
- **Big files away from home** fail above 100 MB (Cloudflare). Nothing the app
  can do; do big jobs at home.

## Build and install (no Apple signing needed)

1. New Xcode project, iOS App, SwiftUI, iOS 16+ target. Expected size:
   roughly 150 to 250 lines of Swift in 2 to 3 files.
2. Build unsigned:
   `xcodebuild -scheme <Name> -configuration Release -sdk iphoneos -derivedDataPath build CODE_SIGNING_ALLOWED=NO`
3. Package: `mkdir Payload && cp -r build/Build/Products/Release-iphoneos/<Name>.app Payload/ && zip -r <Name>.ipa Payload`
4. AirDrop or Files the `.ipa` to the iPhone, import in LiveContainer.

The app source holds no secrets (URLs only), so it can live in its own repo.
This homelab repo is public; don't put credentials or API keys in either.

## Test checklist

- [ ] At home on Wi-Fi: badge says Home, LAN page loads, login works.
- [ ] On mobile data: badge says Away, public page loads, login + 2FA works.
- [ ] Switching Wi-Fi to mobile data then reopening the app switches address.
- [ ] Face ID on launch; passcode fallback works; app-switcher snapshot is blank.
- [ ] Upload from Files, Photos and camera.
- [ ] Download a result (e.g. Compress), save it to Files.
- [ ] All of the above inside LiveContainer, not just the Xcode simulator.
