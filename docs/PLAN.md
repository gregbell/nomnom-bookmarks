# Build plan

One milestone at a time. Stop at the end of each, show Greg what works, and wait for him.

As of late December 2026 the latest stable Flutter is 3.50.4 (Dart 3.14.4). The project uses what Nix has, 3.50.3 (Dart 3.14.3). In 3.50 the Material and Cupertino libraries bundled with Flutter were deprecated in favor of the separate `material_ui` and `cupertino_ui` packages, so many tutorials and older packages are out of date. Check the current migration notes first.

## 1. Skeleton and risky bits

Flutter project with Linux, Android, iPhone, Mac and Windows targets. Theme, fonts and icon in place. GitHub Actions builds every target on each push, including an **unsigned** iPhone build on a Mac runner. Greg has no Mac, so this has to work from the start.

Also prove, with throwaway code: both sign-in callbacks (`docs/GITHUB.md`), keychain storage on Linux, and that an iPhone share extension can be added by script and built in the cloud.

Done when: all targets build in CI, the Linux app opens showing the right fonts and colors, and there is a short note on each risky bit.

## 2. Core library

File format, merge, sync against GitHub using a test repo and a dev token. A small command-line tool: `nomnom save`, `list`, `sync`.

Done when: every test listed in `docs/DATA.md` passes, and two local folders editing at once through a real GitHub repo end up identical.

## 3. Linux app

Links, tags, search, save with title fetching, edit, delete, undo, import, light and dark. Real sign-in and first-run setup. `nomnom://` links and the terminal command. Summaries.

Done when: Greg can sign in from nothing, import an old export, and use it every day.

## 4. Android

Phone layout matching the screens, share menu, on-device summaries where supported.

Done when: sharing a page from the browser takes two taps, works offline, and syncs later.

## 5. iPhone

Share extension first: it only writes to a shared inbox, and the app does the network work. Then the full app, then TestFlight from CI. Needs Greg's paid Apple developer account (US$99 a year).

Done when: the app is on Greg's phone through TestFlight.

## 6. Mac and Windows

Packaging, signing where it is worth it, releases on GitHub. Linux as AppImage or Flatpak.

## What only Greg can do

- Create the `nomnom-template` repo from `template-repo/` (mark it as a template)
- Register the GitHub App, to finish the sign-in test from milestone 1 (`spike/signin/README.md`)
- Buy nomnombookmarks.app, only if `nomnom://auth` fails the sign-in test and phones need an `https` link instead
- Apple account, before milestone 5
