# Build plan

One milestone after another. Since December 28, 2026, Greg wants the whole app built without stopping after each one, and without manual tests for him to do. Prove things with automated tests, and say plainly what could not be proven that way.

As of late December 2026 the latest stable Flutter is 3.50.4 (Dart 3.14.4). The project uses what Nix has, 3.50.3 (Dart 3.14.3). In 3.50 the Material and Cupertino libraries bundled with Flutter were deprecated in favor of the separate `material_ui` and `cupertino_ui` packages, so many tutorials and older packages are out of date. Check the current migration notes first.

## 1. Skeleton and risky bits (done December 28, 2026)

What the risky bits showed is in `docs/notes/milestone-1.md`.

Flutter project with Linux, Android, iPhone, Mac and Windows targets. Theme, fonts and icon in place. GitHub Actions builds every target on each push, including an **unsigned** iPhone build on a Mac runner. Greg has no Mac, so this has to work from the start.

Also prove, with throwaway code: both sign-in callbacks (`docs/GITHUB.md`), keychain storage on Linux, and that an iPhone share extension can be added by script and built in the cloud.

Done when: all targets build in CI, the Linux app opens showing the right fonts and colors, and there is a short note on each risky bit.

## 2. Core library (done December 28, 2026)

File format, merge, sync against GitHub using a test repo and a dev token. A small command-line tool: `nomnom save`, `list`, `sync`.

Done when: every test listed in `docs/DATA.md` passes, and two local folders editing at once through a real GitHub repo end up identical.

## 3. Linux app (built December 28, 2026)

Links, tags, search, save with title fetching, edit, delete, undo, import, light and dark. Real sign-in and first-run setup. `nomnom://` links and the terminal command. Summaries.

Done when: Greg can sign in from nothing, import an old export, and use it every day.

What was checked and how: `docs/notes/milestone-3.md`. Still open: Greg using it with a real repo.

## 4. Android (built December 28, 2026)

Phone layout matching the screens, share menu. No summaries (`docs/notes/milestone-4.md`).

Done when: sharing a page from the browser takes two taps, works offline, and syncs later.

## 5. iPhone

Share extension first: it only writes to a shared inbox, and the app does the network work. Then the full app, then TestFlight from CI. Needs Greg's paid Apple developer account (US$99 a year).

Done when: the app is on Greg's phone through TestFlight.

## 6. Mac and Windows

Packaging, signing where it is worth it, releases on GitHub. Linux as an AppImage and a Nix package. Not Flatpak: its sandbox keeps the app from running the user's own summary command.

## What only Greg can do

- Say if a choice under "Chosen while building" in `docs/SPEC.md` is wrong
- Before anyone else can use the app: in the GitHub App's settings, make a private key (GitHub needs one to exist before the app can be installed) and delete the downloaded file. NomNom never uses it
- Before a release: put the client secret in the repo's Actions secrets
- Before an Android release: make a signing key and keep a copy safe (`android/key.properties.example`). Updates only install over an app signed with the same key
- Apple account, before milestone 5
