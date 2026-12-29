# Milestone 6: Mac, Windows and releases

December 28, 2026.

GitHub Actions packs every app on each push: `NomNom-x86_64.AppImage`, `NomNom-android.apk`, `NomNom-mac.zip`, `NomNom-windows.zip`, `NomNom-chrome.zip` and `NomNom-iphone.ipa`.

## Making a release

1. Change `version` in `pubspec.yaml`. The button has the same one, in `extension/manifest.json`. Raise the number after the `+` too: Android and Apple go by that one.
2. `git tag v0.1.0 && git push origin v0.1.0`
3. When the build is done, a **draft** release with all files is waiting on GitHub. Read it, then publish it.

The build takes these from the repo's Actions secrets. It works without them, with the limits given.

| Secret | What it is | Without it |
| --- | --- | --- |
| `NOMNOM_CLIENT_SECRET` | The GitHub App's client secret | People sign in with a code instead of in the browser |
| `ANDROID_KEY` | The signing key: `base64 -w0 android/nomnom.jks` | The app is signed with a throwaway key, and **cannot be updated later** |
| `ANDROID_KEY_PROPERTIES` | The contents of `android/key.properties` | As above |

## Linux: AppImage

Made from the Nix package, so there is one Linux build. The programs are pointed at the system's own loader and GTK. GitHub runs it in plain Debian 13 and Ubuntu 24.04 (`tool/test-appimage.sh`).

- It needs glibc 2.38 because of the keychain plugin, which is compiled against the C library from Nix.
- An AppImage does not register `nomnom://` links. A tool such as Gear Lever or AppImageLauncher does that from the desktop file inside. Sign-in does not need them.

## Mac

- **No sandbox.** The app has to run the summary command that people choose, and it shares its data folder with the `nomnom` command. This rules out the Mac App Store.
- The command is in `Contents/Helpers`, because "NomNom" and "nomnom" are the same name on a Mac's disk. It is for Apple chips only. The app itself also runs on Intel.
- The signature is "ad hoc", so people have to allow the app once. A real one comes with the paid Apple account that the iPhone needs anyway.

## Windows

- A zip, without an installer. The app registers `nomnom://` for the current user at every start, so it still works after the folder moves.
- Microsoft's C++ libraries are in the folder, for computers that do not have them.
- Without a certificate Windows warns on first start. Certificates cost money every year, so this is left as it is.
