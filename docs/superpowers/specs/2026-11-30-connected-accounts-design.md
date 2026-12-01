# Connected accounts (Instagram, TikTok): design

Date: 2026-11-30. Decided with the author in the conversation of the same day. First designed for Instagram alone; the author added TikTok and asked for a separate screen in Settings, because other sites will follow. What is said about Instagram below applies to each site in the list.

## Why

Instagram restricts some videos to signed-in accounts. Mixtape currently rejects them right away, with the label "Video only for signed-in accounts" (failure code `login`). The author wants to be able to download them by connecting their own account.

## What we want

- Sign in to Instagram from the app, once, and be able to sign out.
- Videos refused for lack of an account then download.
- The account is used as little as possible: too many signed-in downloads can get it banned.

## What we don't want

- Mixtape seeing or keeping a password.
- The `play` flavor containing anything of this feature: no screen, no code, no text. It is not "switched off", it is absent. No way to enable it remotely.
- Sites other than Instagram and TikTok: not in this batch, but the list of sites is built to grow (one line per site: name, login page, domain, name of the session cookie).
- More rows in the Settings screen: everything sits behind a single row, "Connected accounts", which opens a separate screen.
- The warning about the risk of the account being banned: planned, but for a second step.

## Project rule changed

`CLAUDE.md` said: "Mixtape never signs in to an account". It becomes: Mixtape signs in to an account only if the user connected it themselves in Settings, for the sites in the list (Instagram, TikTok), in the `full` flavor only. The session stays in the app's private folder and never leaves it (no log, no backup, no Git).

## Approaches considered

1. **Instagram's login page inside the app, session kept, used as a last resort** (chosen). The user signs in on the real page; the app keeps only the session cookies and passes them to yt-dlp when a download is refused for lack of an account.
2. Ask for username and password in the app and pass them to yt-dlp. Rejected: the app would see the password, and two-factor authentication gets in the way.
3. Manually import a cookie file exported from a browser. Rejected: unusable on a phone.

Rejected variant of 1: use the session for every Instagram download. Simpler, but uses the account for every video, so a higher risk of being banned.

## How it works

### Signing in

- Settings → "Connected accounts" opens a separate screen: one row per site (Instagram, TikTok), with its state. Not connected: "Sign in", which opens an Android screen with the site's login page in a WebView (`https://www.instagram.com/accounts/login/`, `https://www.tiktok.com/login/phone-or-email/email`).
- As soon as the site's `sessionid` cookie exists, the screen writes the site's cookies in Netscape format to `files/accounts/<site>.txt` (the app's private folder), clears the WebView's cookies and closes.
- Connected: the row says "Connected" and offers "Sign out", which deletes the file and clears the WebView's cookies.
- Signing in "with Google" or "with Facebook", offered by these pages, may be refused in a WebView: the site's own username and password are what works for sure.
- Closing the screen without signing in changes nothing.

### Downloading

In the download job (`YtDlp.kt`), for a link from a site in the list:

1. First attempt without an account, as today.
2. If it fails because the site requires an account (Instagram's `login` code, or a yt-dlp message that mentions signing in or cookies, which is the case for TikTok) and the site's session file exists: second attempt with `--cookies` on a copy of the file (yt-dlp rewrites the file it is given).
3. If this second attempt fails again for the same reason: the session is no longer any good. Failure with a new code, `session`, labelled "Session expired: sign in again in Settings → Connected accounts"; the usual failure notification. The session file is left in place (it is up to the user to sign in again).

The download code still doesn't read the library: it only reads this session file.

### From a failed video

The menu of a video from one of these sites, with a `login`, `session` or `blocked` failure, gains "Sign in to Instagram" (or TikTok) as long as the account is not connected, or its session has expired (`full` flavor). After a successful sign-in, the video is retried. "Retry the download" already exists and is enough when already signed in.

## Where the code goes

- `android/app/src/full/kotlin/…/Accounts.kt` (the list of sites, the session files, the calls coming from Dart) and `AccountLoginActivity.kt`, declared in `src/full/AndroidManifest.xml`.
- `android/app/src/play/kotlin/…/Accounts.kt`: same interface, empty (no site, no file, no recognized call). `YtDlp.kt` and `PlatformChannel.kt`, shared, only call this interface.
- Android label for the `session` failure: in `src/full/res/`.
- Dart: `core/accounts.dart` (when to offer signing in, in pure Dart), `bridge.dart`, `ui/accounts_screen.dart` (route `/accounts`), a row in `settings_screen.dart`, an entry in a video's menu, all behind the `hasAccounts` constant, which the compiler resolves. Texts in French and English in `l10n/strings.dart`.

## Verification

- Dart tests for what is in pure Dart (label of the `session` code, condition for showing the menu entry if it is isolated in `lib/core/`).
- Build of both flavors; check that the `play` APK contains neither the `AccountLoginActivity` class nor the strings "accounts/login" and "accountLogin".
- Signing in itself and a signed-in download can only be checked on the phone, by the author: to add to `docs/phone-checklist.md`.

## Left to the implementer

- The exact detection of the end of sign-in in the WebView (page loaded, or watching the cookie).
- The WebView's user agent, if Instagram refuses the default one.
