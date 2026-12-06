# Phone checklist

Status as of 2026-11-28, after the switch to the "everything on the phone" mode.

## Already verified on the Pixel 11 Pro (Android 17), over the cable

These tests were run with the phone locked, simulating shares through adb and reading the files produced. No screen was looked at.

- Share to a collection: the video is downloaded with the app closed, stored in `Movies/Mixtape/<collection>`, then marked ready when the app opens, with title, duration and thumbnail.
- Instagram, TikTok and YouTube.
- Audio only: M4A file in `Music/Mixtape/<collection>`.
- Link that doesn't exist: three spaced-out retries, then failure and a "Video not downloaded" notification.
- Duplicate found after download: extra file deleted, entry removed.
- Collection renamed during a download: the file ends up in the right folder.
- "Lost" download (no scheduled job): restarted when the app opens.
- Release build, with code shrinking: a full download completes.
- `play` flavor: YouTube refused, TikTok accepted.

## Never verified: everything you see or hear

Try in this order. The phone already has a test collection "Danse" with five ready media items (one of them audio only) and one failure.

### 1. Playback (the heart of the product)

- Open "Danse", tap a video.
- Expected: the video plays, then the next one follows. The audio-only item (YouTube "Me at the zoo") shows its thumbnail.
- Lock the phone, put it in a pocket: the sound keeps going and the media items follow one another.
- This is the most uncertain point: the player has never played a file from the visible folder. If it stays silent or black, note the message and run `adb logcat` during the test.

### 2. Controls

- Playback notification, lock screen, headset buttons: pause, next, previous.

### 3. Sharing from a real app

- In Instagram or TikTok: Share → Mixtape (further down the list the first time).
- Expected: the "Add to…" sheet over the app, with the "Audio only" switch above the collections. After choosing, an "Added to …" message and back to the original app.
- A "Mixtape is downloading a video" notification appears then disappears.
- Reopen Mixtape: the video is in the collection.

### 4. Grid and progress

- During a download, app open: the thumbnail shows a filling circle.
- Failed video: error icon; a tap opens the menu with "Retry the download".

### 5. Management

- Rename a collection: its folder in `Movies/Mixtape` changes name (check in the Files app).
- Move a video to another collection: the file changes folder.
- Delete a video: the file disappears from the phone.
- Delete a non-empty collection: choice between moving and deleting everything.

### 6. Failure notification

- Tap the "Video not downloaded" notification: the app opens on the collection concerned.

### 7. Settings

- "Download on Wi-Fi only": on mobile data, a share waits for Wi-Fi.
- "Hide media from the gallery": the videos leave the gallery (and the audio leaves the music player), playback in Mixtape still works; unchecking it brings them back. The mechanism was verified over the cable on 2026-11-29 with a test `play` build (direct download into `Movies/.Mixtape`, visible → hidden → visible, MediaStore re-read at each step); the switch itself and the effect in the gallery were not looked at.
- "Update yt-dlp": shows the version after the update.

### 8. Direct share shortcuts

- After one or two shares, recent collections appear in the top row of Android's Share menu. Tapping them adds as video, with no sheet.

### 9. Hidden side (hidden collections)

Installed on 2026-11-29. Nothing has been seen on screen: only the analysis, the `lib/core/` tests, the build and app startup are verified.

- A collection's menu (long press on its card, or ⋮ in the collection) → "Move to the hidden side": the first time, an explanation; then Android's sheet (fingerprint, otherwise the phone passcode); the collection leaves the home screen and the home screen flips to the hidden side.
- Hidden side: cooler background, mirrored logo, "Hidden side" and the "PRIVATE" badge, amber padlock at the top right. The flip takes about half a second.
- Padlock, back, or leaving the app: the home screen returns to the main side. Nothing of the hidden collection remains there (card, "Recently added", "resume", counter).
- Long press on the home screen logo: Android's sheet, then the hidden side. With no hidden collection, the long press does nothing.
- Android's sheet: if the fingerprint fails, the phone passcode is offered. Cancel stays on the main side, with no message.
- Playing a hidden collection, screen locked: the notification says "Now playing", with no title or thumbnail; playback continues from item to item. Back in the app (main side), the mini player says "Now playing"; tapping it asks for the fingerprint.
- Sharing from another app: the "Hidden side" row at the bottom of Mixtape's sheet, the fingerprint, then the hidden collections. The message says "Added to the hidden side". Look closely: the share sheet must stay open during the fingerprint prompt, including if you go through the phone passcode.
- During and after a download to the hidden side: the notification doesn't give the title; the video doesn't appear in the gallery.
- Hidden side open: a screenshot is refused, and the preview in recent apps is black. Settings (from the hidden side) → "Allow screenshots on the hidden side" makes them possible.
- Move a video from a public collection to the hidden side: long press on the video → "Move to another playlist" → "Hidden side" row at the bottom of the list → fingerprint → choose the hidden collection. The app is then on the hidden side.
- "Move out of the hidden side" in a hidden collection's menu: it returns to the home screen and to the gallery.
- The `play` flavor has not been built with the hidden side.

To do over the cable once a collection has been moved to the hidden side: `adb shell ls /sdcard/Movies/.Mixtape/` must show its folder and `adb shell ls /sdcard/Movies/Mixtape/` must no longer show it; `adb shell dumpsys notification --noredact` must contain neither a title nor a collection name during a hidden download or playback; a simulated share with the collection's id must add nothing without going through the sheet.

### 10. Android Auto

Written on 2026-11-30. Nothing has been seen in a car: only the analysis, the catalog tests (`test/car_test.dart`) and the build are verified.

- First, on the phone: Android Auto → Settings → tap "Version" ten times for developer mode → ⋮ menu → Developer settings → check "Unknown sources". Without this, an app installed outside Google Play doesn't appear in the car.
- Mixtape is among the car's music apps.
- Two tabs: "Mixtapes" (at the top "Resume "…"", then the collections, the last one played first) and "Recent" (the thirty latest media items).
- A collection: "Play all", "Shuffle", then its media items. Tapping an item starts the collection at that point; playback continues from item to item.
- No hidden-side collection, none of its titles, neither in the lists nor by voice. While playing a hidden collection started from the phone, the car shows "Now playing", with no thumbnail.
- Car connected, app never opened since the phone restarted: the catalog still shows (the app's engine starts with no screen). This is the most uncertain point.
- "Play" from the car or the headset when nothing is loaded: the last collection played resumes at its last video.
- By voice: "play Feel good on Mixtape" starts the collection with that name.
- Seen by the author on 2026-11-30: the tabs, resume, the collections and playback work; the thumbnail showed full screen, but neither in the lists nor on the player card in split screen (next to the GPS).
- 2026-12-05: the author confirms Android Auto works very well in a real car.
- Fixed afterwards, never seen: images now go through a `content://com.intee.mixtape.art/…` address (`ArtProvider.kt`), readable by Android Auto. To check: thumbnails in "Mixtapes" (each collection's cover, the media item's image for "Resume"), in a collection ("Play all", "Shuffle", each item) and in "Recent"; the player card in split screen; the lock screen and the phone notification still with their image. A hidden-side collection played from the phone stays without an image.

### 11. Sending a mixtape to someone

Written on 2026-11-30. Nothing has been seen on screen: only the analysis, the tests (`test/mixtape_share_test.dart`) and the build are verified.

- A public collection's menu (long press on its card, or ⋮) → "Send to someone": Android's Share menu opens on a message "Mixtape “name” · N videos", followed by the numbered links, with "(audio only)" after those that are. Failed videos are not included. Mixtape doesn't offer itself as a target.
- The row doesn't exist for a hidden-side collection, nor for a collection with nothing to send.
- Instagram and TikTok links are sent without their tail (`?igsh=…`), which identifies the sender's account.
- On arrival, through sharing: in the messaging app, share the message to Mixtape. A "Received mixtape" sheet gives the number of videos, the name (editable) and "Create the mixtape". The collection appears on the home screen, the videos download one after the other and are stored in the message's order.
- On arrival, through the clipboard: copy the message, then Settings → "Import a mixtape". Also works with a plain list of links. From the open hidden side, the collection is created hidden.
- A shared text that contains several links but not the "Mixtape “…”" header is handled as before: only the first link is added.
- To try with a real messaging app: not all of them offer "Share" on a text message (in that case, copy then import).

Over the cable: `adb shell am start -n com.intee.mixtape/.ShareActivity -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT "Mixtape « Essai » · 2 vidéos https://… https://…"` must open the "Received mixtape" sheet.

### 12. English

- Switch the phone to English (Settings → System → Languages), reopen Mixtape.
- Expected: every screen in English, tutorial included ("Tap Share", "Choose Mixtape"…); the share sheet; the download and failure notifications; "Hidden side" for the hidden side.
- Look closely: texts that are too long and overflow or get cut (buttons, badges, tutorial caption).
- Switch back to French while the app is running: the screens must go back to French without restarting it.
- Settings → "Language": choose "English" on a phone set to French. Expected: every screen switches to English right away, you stay on the settings; the share sheet and download notifications follow; the choice holds after closing the app. "Phone language" brings French back.

### 13. Connected accounts (`full` flavor)

None of this has been tried: signing in can only be done on the phone, with a real account.

- Settings → "Connected accounts": a separate screen, with Instagram and TikTok, "Not connected".
- "Sign in" on Instagram: Instagram's login page opens. Sign in with username and password (signing in with Facebook or Google may be refused in this screen). Expected: the screen closes by itself as soon as you are signed in, the row changes to "Connected".
- If the screen doesn't close although you are signed in, or if the page refuses to show: note it, this is the most uncertain point.
- Share an Instagram video that was failing with "Video only for signed-in accounts". Expected: it downloads. In `adb logcat -s MixtapeDownload`, a single start, no failure.
- A video already failed as "signed-in accounts only": its menu offers "Sign in to Instagram" while not signed in, then retries it. Once signed in, "Retry the download" is enough.
- Same steps with TikTok.
- "Sign out": the row goes back to "Not connected"; the same video fails again.
- `play` flavor: no "Connected accounts" row in the settings.

### 14. Adding from the phone

Written on 2026-11-30 (branch `ajout-depuis-le-telephone`, merged into `main` the same day). Verified on the Pixel over the cable with the `full` debug build, then the `full` release build was installed on top and launched without a crash (`adb logcat -d -s AndroidRuntime:E flutter:E` empty). The author hasn't judged anything yet.

Method: install through adb, simulated taps (`adb shell input`), screenshots (`adb shell screencap`), reading the files (`adb shell ls`, `run-as`). Five test copies in `Movies/EssaiMixtape`, a test collection "EssaiLocal", deleted afterwards. Video access ("Allow all") and media management (`MANAGE_MEDIA`) were granted by hand.

Seen in screenshots and confirmed in the files:

- Home screen: the "+" opens the "New playlist" / "Add from this phone" sheet.
- Picker screen: folders ("Recent" at the top, Mixtape's folders absent), grid by date with duration, numbered amber selection, "Add 2 videos" button, mosaics of 1 to 4 previews.
- From the home screen: "Add to…" list with "New playlist"; "2 videos for EssaiLocal / Where should they live?" sheet.
- Link: media items `source: local`, `linked: true`, `media_path` at the original location, thumbnails written, files untouched; message "2 items added to EssaiLocal".
- In a collection: round "+" button next to "Play" and "Shuffle"; files already there are greyed out and marked with the wave.
- Move without the permanent permission: copy into `Movies/.Mixtape/EssaiLocal/` ("Hide media from the gallery" setting on), Android's "Allow Mixtape to delete this video?" dialog. "Deny" keeps the original, with the message "Added to EssaiLocal. 1 original was left in place." then the "Move without confirmation?" offer.
- Move with the permanent permission: no dialog, originals deleted, copies in place. A moved file whose original stayed appears greyed out (no double add).
- Collection: chain link on linked media items, "5 videos · 12 min · 2 linked"; a link's menu ("Move into Mixtape", "Remove from Mixtape"); "Remove" leaves the file untouched.
- Linked file deleted through adb: thumbnail marked with an exclamation mark, menu "The file is gone from the phone"; "Find the file…" links another file and clears the failure.
- Deleting the mixed collection: "Delete all: 3 videos stored in Mixtape will be deleted from the phone. 1 linked video stays where it is: only its link is removed." Afterwards `Movies/.Mixtape/EssaiLocal` is gone; the linked file and the original that stayed are untouched.
- Flavors: `dumpsys package` shows `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, `READ_MEDIA_VISUAL_USER_SELECTED` and `MANAGE_MEDIA` for `full`. On the built APKs, `aapt dump permissions` doesn't find `MANAGE_MEDIA` in `play`, and the five connected-account strings aren't there either.

Still to try:

- The Sounds tab: the audio permission dialog shows, but the list, the selection and adding a sound have not been seen.
- "Move into Mixtape" from a linked media item's menu; the thumbnail redone after "Find the file…"; the "Find the file" title of the picker screen.
- Partial video access ("Allow limited access") and the "Allow all" row.
- Everything on the hidden side: adding, the "They stay visible in the phone's gallery" card, the message when a collection with links is moved to the hidden side, closing the hidden side during a move.
- The "Move without confirmation" row in Settings; the English of all these screens.
- Two files with the same name moved into the same collection; a large file ("Moving 2 of 3" progress); playing a linked media item that has become unreadable.
- Sending a mixtape that contains media from the phone ("were not sent" message).
- The `play` flavor on the phone.

Implementation choices for the author to judge:

- "This week" means the last six rolling days; a month from another year is followed by the year.
- Inside a folder, the title stays "Add to …" and the folder becomes the subtitle.
- The final message chains sentences with full stops.
- "Find the file…" only exists for linked media items, and the thumbnail is then redone.
- The player's share button is hidden for a media item with no original link.

After the overall review (same day), a last round of fixes: the hidden side closes if you really left the app during an Android dialog, the Android move and delete code refuses any file outside Mixtape's folders, deleting the originals is only announced if it happened, and the Settings count ignores linked media items. Re-verified over the cable with this version (`full` debug): three copies moved with no dialog (copies in `Movies/.Mixtape/EssaiLocal/`, originals deleted), then collection deleted (folder gone). The final `full` release build is installed and starts without a crash; `play` rebuilt and re-checked (no `MANAGE_MEDIA`, none of the connected-account strings).

Hidden side and Android dialogs, to try with the fingerprint (never seen):

- On the hidden side, without the permanent permission, start a move then press Home during the "Allow Mixtape to delete…" dialog: on return, you must be on the main side.
- **Bug fixed in the code, to try with the fingerprint**: the delete dialog can stay open in Mixtape after Home. Before, on returning, you saw the hidden side behind it, and answering it left the hidden side open without a fingerprint. Now, leaving during this dialog is never forgiven, and a curtain covers the app as soon as it leaves the screen. To try: hidden side, move, Home during "Allow Mixtape to delete…", then reopen Mixtape from recent apps. Expected: if the dialog is still there, nothing of the hidden side behind it (a plain background); answering it (Allow or Deny) leads to the main side's home screen, and the hidden side asks for the fingerprint again. The final message doesn't mention the hidden collection: nothing after "Allow" or "Deny", only "the video couldn't be added" if a copy failed. Not applicable when the permanent permission is granted (no dialog).
- The full-screen "Select photos and videos" picker (partial access) follows the old rule: answering it normally stays on the hidden side; you see a plain background for a moment on return. Home during this picker, then back through recent apps and answer: the hidden side stays open (accepted limitation, the picker shows nothing of the hidden side).
- **Known gap, left as is**: pressing Home during this full-screen picker, then coming back to it through recent apps and answering it (or going back) returns to the hidden side without a fingerprint. The picker itself shows nothing of the hidden side. Ideas: don't forgive if the screen turned off during the dialog, or beyond a certain time; the only safe rule would be to ask for the fingerprint again after this picker.
- Swiping Mixtape away from recent apps during an Android dialog, hidden side open: it must reopen on the main side.
- Answering the permission or delete dialog normally: you stay on the hidden side.
- Opening "Media management" or the app's settings from the hidden side closes it: this is intended.

Over the cable: after an add, `adb shell ls` on the original folder (a linked media item must stay there) and on `/sdcard/Movies/.Mixtape/<collection>/` (a moved media item must be there, and no longer at the original location).

### 15. Chosen images (audio without an image)

Written on 2026-11-30. Verified by the `lib/core/` tests and the `full` release build only; never installed over the cable, never seen on screen.

- A media item's menu (long press): "Choose an image…" opens Android's photo picker (no permission asked); the image appears on the thumbnail, in "Recently added", on the player's round thumbnail and in the notification. Then "Change the image…" and "Remove the image" (the thumbnail goes back to the note, or to the original thumbnail).
- A collection's menu (⋮): "Choose an image…" ("Cover, and image for audio without one"). It becomes the cover (cover view, home screen), and media items without an image take it. "Use as cover" on a media item then takes precedence over it.
- A very large or rotated image (photo taken in portrait): check that it isn't lying on its side.
- Hidden side: choosing an image doesn't close it; the notification for a hidden-side audio item stays without an image.
- Changing the image of the audio item being played: the player keeps the old one until the next playback (accepted limitation).
- Over the cable (debug build): `run-as com.intee.mixtape ls files/thumbs` must show `image-<id>-<date>.jpg` files, and the old one must disappear when the image is changed or removed.

## Known limitations

- The hidden side is about discretion, not a vault: its files are in `Movies/.Mixtape` and `Music/.Mixtape`, readable by a file manager that shows hidden files or by a connected PC. Anyone who knows the phone's passcode can open it.

- After uninstalling, the files stay in `Movies/Mixtape` and `Music/Mixtape`, but the reinstalled app starts from an empty library.
- Videos appear in the phone's gallery, except with the "Hide media from the gallery" setting.
- Both flavors write to the same `Mixtape` folders, without being able to touch each other's files.
- No trash: a deletion is final.
