# Milestone 5: iPhone

December 28, 2026. Checked in a simulator on GitHub's Mac (`tool/test-iphone.sh`), because Greg has no Mac. The test taps through the real app and the real Safari, with a stand-in GitHub.

| What | Result |
| --- | --- |
| Sign in: Safari opens, asks, and goes back to the app through `nomnom://auth` | Works |
| Share a page from Safari's own share menu, with title and description filled in | Works |
| Tag suggestions in the share sheet, from the tags in use | Works |
| Save, open the app, and the link is there | Works |
| The link reaches the stand-in GitHub | Works |

**Not checked:** a real iPhone, the real GitHub from an iPhone, sharing from other apps than Safari, and summaries with Apple's model, which a simulator on GitHub does not have.

## The share sheet

`ios/ShareExtension` is a small program of its own, written in Swift. It only has to write one file, so it does without Flutter.

- It uses no network and cannot read the GitHub sign-in. In Safari the page itself supplies the title and description (`Page.js`). From other apps it gets only the address, and the app looks up the title later.
- After a tap on Save it writes one small file to a folder it shares with the app (an App Group). `inbox.dart` moves it to the links when the app opens or comes back to the front. The file goes away only after the link is on disk.
- So a link shared on an iPhone **reaches GitHub the next time the app is opened**, not before. On Android it goes right away.
- It cannot see the saved links. When an address is saved already, the new tags are added and everything else stays as it was.
- The app leaves the names of the tags in the shared folder, for the suggestions.

## Summaries

`ios/Runner/Summaries.swift` uses Apple's on-device model (iOS 26 and newer, with Apple Intelligence on). It gets no tools. It takes about 4,000 tokens, so the app sends the first 9,000 letters, and tries once more with 2,500 if the model refuses.

## The sign-in stays on one phone

The keychain item is marked "this device only", so it is not in backups. GitHub replaces the pair of tokens on every renewal: a copy on a second phone would sign the first one out.

## The Xcode project

The targets were added by a script, on Linux, with the `xcodeproj` Ruby gem. Nobody has to open Xcode. The share sheet has to be embedded before Flutter's "Thin Binary" step, or Xcode reports a dependency cycle. The app needs iOS 16.

## On your own iPhone, from Linux, without paying Apple

Any Apple account can sign an app for its own phone. Apple's limits: the app stops opening after 7 days until it is installed again, and a phone takes 3 such apps.

1. Get `NomNom-iphone.ipa`: the `iphone` download of a Build run on GitHub, or `tool/pack-iphone.sh` on a Mac.
2. NixOS: `services.usbmuxd.enable = true;`, so the computer can talk to the phone. Plug it in, unlock it and tap Trust.
3. `nix run nixpkgs#impactor`, sign in with an Apple account, open the file and install.
4. On the phone: Settings, Privacy & Security, Developer Mode on. Then Settings, General, VPN & Device Management, and trust the account.

Installing again within or after the 7 days keeps the links and the sign-in, as long as the same Apple account signs.

Read in Impactor's source (2.7.3): the password goes to Apple only. A server run by volunteers (`ani.f1sh.me` or `mac-ani.jkcoxson.com`) supplies the numbers that make the computer look like a Mac. Its project was archived on December 4, 2026, so it may stop working. It adds the account's code to the app's ID and to the name of the shared folder. The app reads the new name from Apple's profile (`sharedGroup` in `store.dart`, and `Draft.swift`).

**Not checked:** any of this on a real phone.
