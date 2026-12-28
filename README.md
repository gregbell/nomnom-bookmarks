# NomNom Bookmarks

Save the good links. Bookmarks with tags, kept as plain files in a GitHub repo that you own.

It runs on Linux today: save, tag, search, import, and sync with GitHub. Android, iPhone, Mac and Windows build from the same code and come next. `docs/PLAN.md` says what is done.

## Run it

You need [Nix](https://nixos.org) with flakes. Everything else comes from the flake.

    nix run        # build and open the Linux app
    nix develop    # a shell with Flutter, the Android SDK and a JDK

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

## What is here

- `CLAUDE.md`: project rules, read by Claude Code on start
- `docs/`: spec, data format, GitHub setup, design notes, build plan
- `lib/`, `test/`: the app
- `packages/core/`: file format, merge, sync, GitHub and the `nomnom` command, in plain Dart
- `tool/`: scripts for icons and for tests against a keyring and a real repo
- `spike/`: an experiment with the iPhone share extension, until milestone 5
- `design/screens/`: a picture of every screen
- `design/prototype/`: the clickable design. Open `phone.html` or `computer.html` in a browser
- `assets/`: Gabarito and Onest fonts (SIL Open Font License) and the app icon. `tool/make-icons.sh` redraws the icon for each platform
- `template-repo/`: what a user's new bookmarks repo starts with

## License

MIT. The fonts have their own license, in `assets/fonts/`.
