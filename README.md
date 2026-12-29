# NomNom Bookmarks

Save the good links. Bookmarks with tags, kept as plain files in a GitHub repo that you own.

It runs on Linux, Android, iPhone, Mac and Windows. There is no server and no NomNom account: the app talks to GitHub and to the pages you save. `docs/PLAN.md` says what is done and what has been tested.

## Install

Files are on the [releases page](https://github.com/gregbell/nomnom-bookmarks/releases) once there is a release. Until then, build it yourself (below).

| System | File | First start |
| --- | --- | --- |
| Linux | `NomNom-x86_64.AppImage` | Make it executable and open it. It needs glibc 2.38 or newer (Ubuntu 24.04, Debian 13), GTK 3 and libsecret. On NixOS use the flake |
| Android | `NomNom-android.apk` | Open the file and allow installing from your browser |
| Mac | `NomNom-mac.zip` | Move the app to Applications. It has no paid Apple signature, so macOS blocks it once: allow it in System Settings, Privacy & Security |
| Windows | `NomNom-windows.zip` | Unpack it anywhere and open `nomnom-app.exe`. Windows warns about an unknown publisher: choose More info, then Run anyway |
| iPhone | `NomNom-iphone.ipa` | Sign it with your own Apple account first (`docs/notes/milestone-5.md`). With a free account it runs for 7 days at a time. TestFlight comes later |

The `nomnom` command comes along on computers. On Linux it is the AppImage itself (`./NomNom-x86_64.AppImage save https://example.com`), on Windows `nomnom.exe`, and on a Mac `NomNom.app/Contents/Helpers/nomnom`. On Mac and Windows it saves and lists, and the app does the syncing.

### The button for Chrome

Saves the page you are on, with tags, in Chrome, Chromium, Edge, Brave or Vivaldi. It needs the app on the same computer. It is not in the Chrome Web Store yet, so for now:

1. Open the NomNom app once.
2. Unpack `NomNom-chrome.zip` somewhere it can stay, or run `tool/pack-extension.sh` and use `build/extension`.
3. Open `chrome://extensions`, turn on **Developer mode**, choose **Load unpacked** and pick that folder.
4. Pin NomNom from the puzzle piece menu.

## Build it

You need [Nix](https://nixos.org) with flakes. Everything else comes from the flake.

    nix run              # build and open the Linux app
    nix build .#appimage # the Linux app as one file for other distributions
    nix develop          # a shell with Flutter, the Android SDK and a JDK

The package has the app and a command, `nomnom`:

    nomnom save https://example.com --tags reading,later
    nomnom list later
    nomnom sync
    nomnom         # opens the app

A build from source signs in with a code that you type on GitHub. Only official builds carry the client secret that the browser sign-in needs (`docs/GITHUB.md`).

Inside that shell, or automatically with direnv (`direnv allow`):

    flutter run -d linux
    flutter test
    (cd packages/core && dart test)
    flutter build apk

The Mac and iPhone apps need a Mac with Xcode, and the Windows app needs Windows. GitHub Actions builds all of them on each push.

To change the Flutter version, run `nix flake update` and put the new version in `.flutter-version`, which is what the Windows build reads.

## Privacy

Nothing goes to us. [PRIVACY.md](PRIVACY.md) says what goes to GitHub, to the pages you save, and to a summary program if you use one.

## What is here

- `CLAUDE.md`: project rules, read by Claude Code on start
- `docs/`: spec, data format, GitHub setup, design notes, build plan
- `lib/`, `test/`: the app
- `packages/core/`: file format, merge, sync, GitHub and the `nomnom` command, in plain Dart
- `tool/`: scripts for icons, for packing the apps, and for tests on real systems
- `extension/`: the button for Chrome
- `ios/ShareExtension/`: the iPhone's share sheet, in Swift
- `design/screens/`: a picture of every screen
- `design/store/`: pictures for the Chrome Web Store
- `design/prototype/`: the clickable design. Open `phone.html` or `computer.html` in a browser
- `assets/`: Gabarito and Onest fonts (SIL Open Font License) and the app icon. `tool/make-icons.sh` redraws the icon for each platform
- `template-repo/`: what a user's new bookmarks repo starts with

## License

MIT. The fonts have their own license, in `assets/fonts/`.
