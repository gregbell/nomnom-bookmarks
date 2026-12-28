# Milestone 4: Android

December 28, 2026. Checked on an emulator with Android 16 and Chrome.

- **Sign-in:** the app opens Chrome, and `nomnom://auth` brings the answer back to the same window. GitHub was a stand-in. The token is kept with Android's keystore.
- **Sharing:** pick NomNom in Chrome's share menu, then Save. Two taps. The sheet opens over Chrome, and Chrome is back in front afterwards.
- **Offline:** with airplane mode on, a shared link is saved with its host as the title. When the app opens with a connection, the link gets its real title and syncs.
- **Release build:** `nomnom://save` and sharing work there too.

**Not checked:** a real phone, and the real GitHub from a phone.

## Why sharing has its own process

The share sheet is a second small app screen (`ShareActivity.kt`, `lib/share.dart`). File locks belong to a process, so running it in a process of its own makes the locks in `docs/DATA.md` protect the links, exactly as they do for the app and the `nomnom` command on a computer.

It syncs right after saving, but never renews the sign-in: that would replace the pair that the main app still has in memory. If the sign-in is too old, the main app syncs the link when it opens.

## No summaries on Android, for now

The plan was Google's on-device model through ML Kit GenAI. The text would stay on the phone, but [Google's terms](https://developers.google.com/ml-kit/terms) say that ML Kit also sends metrics about how the app uses it to Google. [The list](https://developers.google.com/ml-kit/android-data-disclosure) includes identifiers, the phone model and the size of the input, and neither page mentions a way to turn it off. That goes against rule 1 in `CLAUDE.md`: no analytics and no other network calls. So the Summarize button is not there on Android.
