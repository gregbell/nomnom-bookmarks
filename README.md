# NomNom Bookmarks

Save the good links. Bookmarks with tags, kept as plain files in a GitHub repo that you own.

This is early: so far there is a skeleton app with the fonts, colors and icon, and nothing to save links with yet. `docs/PLAN.md` lists what comes next.

## Run it

You need [Nix](https://nixos.org) with flakes. Everything else comes from the flake.

    nix run        # build and open the Linux app
    nix develop    # a shell with Flutter, the Android SDK and a JDK

Inside that shell, or automatically with direnv (`direnv allow`):

    flutter run -d linux
    flutter test
    flutter build apk

The Mac and iPhone apps need a Mac with Xcode, and the Windows app needs Windows. GitHub Actions builds all of them on each push.

To change the Flutter version, run `nix flake update` and put the new version in `.flutter-version`, which is what the Windows build reads.

## What is here

- `CLAUDE.md`: project rules, read by Claude Code on start
- `docs/`: spec, data format, GitHub setup, design notes, build plan
- `lib/`, `test/`: the app
- `spike/`: throwaway experiments. What they showed is in `docs/notes/`
- `design/screens/`: a picture of every screen
- `design/prototype/`: the clickable design. Open `phone.html` or `computer.html` in a browser
- `assets/`: Gabarito and Onest fonts (SIL Open Font License) and the app icon. `tool/make-icons.sh` redraws the icon for each platform
- `template-repo/`: what a user's new bookmarks repo starts with

## License

MIT. The fonts have their own license, in `assets/fonts/`.
