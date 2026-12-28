# Milestone 1: what the risky bits showed

December 28, 2026. The code is in `spike/`, and is not part of the app.

## Sign-in callbacks: half proven

Works on Linux, against a fake GitHub that follows the documented rules (`spike/signin/self-test.sh`): the `127.0.0.1:47823` listener, a `nomnom://auth` link opened through the desktop, the PKCE exchange, and refreshing.

**Not proven yet: that the real GitHub accepts `nomnom://auth`.** That needs the registered app. `spike/signin/README.md` has the steps.

From GitHub's docs, read the same day:

- GitHub App callbacks must match exactly, port included. The rule that ignores the port on `127.0.0.1` is documented only for OAuth Apps. So 47823 has to stay fixed.
- Custom schemes are not listed as allowed or refused. One line suggests they work: the account picker appears "if the application has a non-HTTP redirect URI".
- The client secret is required even with PKCE.
- From January 5, 2027, newly registered apps can only issue expiring tokens. We want those anyway.

For milestone 3: Linux hands the link back as `nomnom://auth/`, with a slash added. Compare the parts, not the text.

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
