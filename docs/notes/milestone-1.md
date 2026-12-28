# Milestone 1: what the risky bits showed

December 28, 2026. The code was in `spike/`. The sign-in and keychain parts are gone now that the app does the same: see commit `36f98e1` for them.

## Sign-in callbacks: both work

Tested on Linux with the real GitHub, the registered app and Chromium (`spike/signin/`):

- `http://127.0.0.1:47823/callback` works, with PKCE.
- `nomnom://auth` works. Tested by opening the link on Linux. Android, iPhone and Mac still need their own test of the app receiving it.
- `127.0.0.1` on a port that is not registered: nothing came back within three minutes. That fits the exact-match rule below.
- Refreshing gave a new pair, and the old access token stopped working at once (401). Access tokens last 8 hours, refresh tokens 182 days.

From GitHub's docs, read the same day:

- GitHub App callbacks must match exactly, port included. The rule that ignores the port on `127.0.0.1` is documented only for OAuth Apps. So 47823 has to stay fixed.
- Custom schemes are not listed as allowed or refused, so the test above is the only proof.
- The client secret is required even with PKCE.
- From January 5, 2027, newly registered apps can only issue expiring tokens. We want those anyway.

- The **Repository creation** permission covers `POST /user/repos` and creating from a template, and nothing else. It works with a user's token.

For milestone 3: some Linux tools hand the link back as `nomnom://auth/`, with a slash added. Compare the parts, not the text.

## Keychain on Linux: works, with two traps

`flutter_secure_storage` 11.2.0 stores, reads back in a new process, and deletes, and the value is encrypted on disk (`spike/keychain/run.sh`, using a private GNOME keyring).

- **With no keyring service, the package crashes the whole app.** Asking D-Bus first whether `org.freedesktop.secrets` exists avoids it. The script proves both.
- **If the keyring is locked and nobody answers the password prompt, the call never returns.** It needs a time limit, and a way to carry on with the token in memory.

Inside Flatpak or Snap the package can fall back to an encrypted file, which `docs/GITHUB.md` rules out.

The package is a Flutter plugin, so a plain Dart `nomnom` command cannot use it. Decide in milestone 3 whether the command hands its work to the app, or both talk to the keyring over D-Bus.

## iPhone share extension by script: works

A Ruby script adds the extension to the Xcode project, and GitHub's Mac builds it unsigned (`spike/share_extension/`). The extension ends up inside the app with a matching version number. The script runs on Linux too, so nobody has to open Xcode.

- The extension has to be embedded before Flutter's "Thin Binary" step, or Xcode is known to report a dependency cycle. The script does this.
- **Not tested: the shared inbox.** The app and the extension share files through an App Group, which needs a signed build and so Greg's Apple account. The extension has not been run, on a phone or in a simulator.

## Mac machines on GitHub can be scarce

On this day several Mac jobs were cancelled after waiting 15 minutes, with "not acquired by Runner". That is a shortage at GitHub, not a broken build. Rerun the job.
