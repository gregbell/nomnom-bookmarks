# The button for Chrome

An add-in for Chrome, Chromium, Edge, Brave and Vivaldi, in `extension/`. Click it on any page and a small save sheet opens, filled in. Save hands the link to the NomNom app on the same computer.

## How it works

1. The click gives the button that one tab, until the tab goes elsewhere (`activeTab`). It reads the address, title and description there, so it also works on pages behind a sign-in.
2. The browser starts the `nomnom` command and passes it one message ([native messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)). The command answers and stops.
3. The command saves to disk, the same way as the app. On Linux it then starts another copy of itself to sync, because a browser may end the first one as soon as it has its answer. On Mac and Windows the app does the syncing: at once when it is open, otherwise when it opens next.

| Message | Answer |
| --- | --- |
| `look`: address, title, description | The cleaned address, the words to fill in, the saved link if there is one, and the tags in use |
| `save`: what is in the sheet, and the link as it was | `new` or `changed` |
| Either | `problem`: `address` (not a web page), `disk`, or `old` (the button is newer than the app) |

The code is `packages/core/lib/src/browser.dart`. All rules about addresses, tags and merging stay there and not in the button.

## Rules

- **No sign-in and no network.** The button never sees the token, and its content security policy blocks every connection.
- **It can look up and save. Nothing else.** No list of links, no delete.
- **Only this button.** The browser lets nothing but our add-in start the command, and the command checks again.
- **Words from pages are only ever shown as text.**
- **Three permissions:** `activeTab`, `scripting` and `nativeMessaging`. No access to other tabs or history.

## How the browser finds the command

A small file named `io.github.gregbell.nomnom.json` says where it is. The app writes it at every start, because an update can move the command, and only for browsers this person has used.

| System | Where |
| --- | --- |
| Linux | `NativeMessagingHosts` in the browser's folder in `~/.config` |
| Mac | The same, in `~/Library/Application Support` |
| Windows | `nomnom-browser.json` next to the command, found through the registry (`main.cpp`) |

Browsers from Flatpak or Snap cannot start programs outside their sandbox, so the button does not work in those.

## The Web Store

Not there yet. It takes a developer account with a one-time fee and two-step sign-in. Then:

1. `tool/pack-extension.sh`, and upload `NomNom-chrome.zip` without publishing it.
2. The store may give the add-in an ID of its own. If it does, copy the public key from its Package page into `key` in `extension/manifest.json`, and the new ID into `extensionId` in `browser.dart` and into `windows/runner/nomnom-browser.json`. A test checks that the three agree.
3. The store asks what each permission is for, and for a privacy policy.
4. Point `buttonPage` in `lib/ui/settings_sheet.dart` to the store.

## Left out

- **Summaries.** Use the app for those: open the saved link there and edit it.
- **Firefox and Safari.** Both work differently. The bookmark in Settings works there.
