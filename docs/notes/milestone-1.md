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

## iPhone share extension by script: waiting for a Mac

The script adds the extension to the Xcode project, and runs on Linux too. Whether the result builds is waiting for a GitHub Mac runner.
