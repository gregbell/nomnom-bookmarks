<div align="center">

<img src="assets/icon/icon-rounded.svg" width="104" alt="The NomNom icon: a mouth with a bookmark for a tongue">

# NomNom Bookmarks

**Save the good links.** Bookmarks with tags, kept as plain files in a GitHub repo that you own.

Linux · Mac · Windows · Android · iPhone · Chrome · Terminal

[Get it](#get-it) &nbsp;•&nbsp; [The apps](#the-apps) &nbsp;•&nbsp; [Your links are files](#your-links-are-files) &nbsp;•&nbsp; [Privacy](#privacy) &nbsp;•&nbsp; [Build it](#build-it)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/linux-dark.png">
  <img src="docs/pictures/linux-light.png" width="880" alt="The NomNom app: tags on the left, links in the middle, and the open link in its tag's color on the right">
</picture>

</div>

## Why you might like it

- **Your links are yours.** Each one is a line of text in your own repo. Read them, search them, script them, or hand them to an AI agent. Delete the app and you still have a tidy set of bookmarks.
- **No server and no NomNom account.** You sign in with GitHub, and the app talks to GitHub and to the pages you save. No analytics and no ads.
- **Saving never waits.** A link lands on your device first and syncs when it can, so it works offline too.
- **Quick to save, easy to find.** Save from the share menu, a button in the browser or a terminal. Tags are suggested as you type, and search looks at titles, descriptions, addresses and tags.
- **Summaries, only when you ask.** Claude Code, Ollama or a command of your own writes them on a computer, and Apple's model does on an iPhone. You read the result before it is saved.

Coming from Pinboard, Delicious or your browser's bookmarks? **Settings → Import links** keeps the tags and dates.

## Get it

There is no release yet. Until then, take the newest build:

1. Sign in to GitHub and open the [latest good builds](https://github.com/gregbell/nomnom-bookmarks/actions/workflows/build.yml?query=branch%3Amain+is%3Asuccess).
2. Pick the one at the top, and scroll down to **Artifacts**.
3. Download the one for your system. It is a zip with the app inside.

| System | Artifact | First start | How far it is |
| --- | --- | --- | --- |
| [Linux](#linux) | `linux` | Make the AppImage executable and open it | In use, with a real GitHub account |
| [Mac](#mac) | `mac` | macOS blocks it once. Allow it in System Settings | Tested on a Mac at GitHub |
| [Windows](#windows) | `windows` | Windows warns once. Choose More info, then Run anyway | Tested on Windows at GitHub |
| [Android](#android) | `android` | Allow installing from your browser or file manager | Tested in an emulator |
| [iPhone](#iphone) | `iphone` | Sign it with your own Apple account first | In use on a real iPhone |
| [Chrome](#the-button-for-chrome) | `chrome` | Load it by hand. The Chrome Web Store comes later | Tested in Chrome on Linux, Mac and Windows |

Then choose **Continue with GitHub**. These builds show a short code to type on GitHub, and NomNom sets up a private repo for your links or uses one you have. It only gets to see the repos you pick.

## The apps

### Linux

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/linux-tag-dark.png">
  <img src="docs/pictures/linux-tag-light.png" alt="The Linux app with the tag book picked: three links are left, and the other tags show how many of those they have">
</picture>

Pick a tag to filter, and another to narrow it down. The counts always show what is left. It works from the keyboard as well: `/` to search, `Ctrl+N` to save, arrows to move and `Enter` to open.

The AppImage is for 64-bit Intel and AMD computers. It needs glibc 2.38 or newer (Ubuntu 24.04, Debian 13), GTK 3 and libsecret. With [Nix](https://nixos.org) you can skip the download. This builds it from source:

    nix run github:gregbell/nomnom-bookmarks

### Mac

<p align="center"><img src="docs/pictures/mac.png" width="700" alt="The Mac app with the save sheet open"></p>

Unpack it and move NomNom to Applications. It has no paid Apple signature, so macOS blocks it the first time: open **System Settings → Privacy & Security** and allow it there. It needs macOS 12 or newer.

### Windows

<p align="center"><img src="docs/pictures/windows.png" alt="The Windows app, just after saving a link"></p>

Unpack it anywhere and open `nomnom-app.exe`. There is no installer. Windows does not know the publisher and says so: choose **More info**, then **Run anyway**.

### Android

<p align="center">
  <img src="docs/pictures/android-share.png" width="31%" alt="Saving a page from Chrome on Android">
  <img src="docs/pictures/android-links.png" width="31%" alt="The links on Android, in dark mode">
  <img src="docs/pictures/android-tags.png" width="31%" alt="The tags on Android as bubbles, in dark mode">
</p>

Share a page from any app, pick NomNom, tap **Save link**, and you are back where you were. It needs Android 7 or newer, and there are no summaries on Android ([why](docs/notes/milestone-4.md#no-summaries-on-android-for-now)).

Builds from before the first release are signed with a throwaway key. Android wants you to uninstall one before you install the next, so let it sync first.

### iPhone

<p align="center">
  <img src="docs/pictures/iphone-share.png" width="31%" alt="Saving a page from Safari on an iPhone">
  <img src="docs/pictures/iphone-links.png" width="31%" alt="The links on an iPhone">
  <img src="docs/pictures/iphone-tags.png" width="31%" alt="The tags on an iPhone as bubbles">
</p>

The same app, with a share sheet for Safari and other apps. A link you share is on the phone at once, and reaches GitHub the next time you open NomNom.

It is not in the App Store. You sign it with your own Apple account and install it over USB, from Linux too: [here is how](docs/notes/milestone-5.md#on-your-own-iphone-from-linux-without-paying-apple). With a free account it has to be installed again every 7 days. It needs iOS 16 or newer.

### The button for Chrome

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="design/store/3-edit-dark.png">
  <img src="design/store/1-save.png" alt="The NomNom button in Chrome, with its save sheet open over a page about sourdough">
</picture>

Click it on any page and the save sheet opens, filled in. If you saved the page before, you get that link to edit. It hands the link to the NomNom app on the same computer, so it has no sign-in and makes no connections of its own.

It is made for Chrome, Chromium, Edge, Brave and Vivaldi. To add it:

1. Open the NomNom app once, so your browser can find it.
2. Unpack `NomNom-chrome.zip` somewhere it can stay.
3. Open `chrome://extensions`, turn on **Developer mode**, choose **Load unpacked** and pick that folder.
4. Pin NomNom from the puzzle piece menu.

In Firefox, Safari and others, use **Settings → Save from your browser → Copy address** and make a bookmark with it. Click that on a page to save it. On Linux this needs the Nix package, or a tool such as Gear Lever that adds the AppImage to your system.

### The terminal

    $ nomnom save https://www.inkandswitch.com/local-first/ --title "Local-first software" --tags essay,sync
    Saved: Local-first software

    $ nomnom list sync
    Local-first software
      https://www.inkandswitch.com/local-first/  #essay  #sync

Leave out the title and the app looks it up when it is open. `nomnom` alone opens the app, and `nomnom sync` syncs on Linux. On Mac and Windows the app does the syncing.

| System | The command |
| --- | --- |
| Linux | The AppImage itself, or `nomnom` with Nix |
| Mac | `NomNom.app/Contents/Helpers/nomnom`, on Apple chips |
| Windows | `nomnom.exe`, next to the app |

## Your links are files

One file for each year, one line for each link:

```json
{"id":"01mawas8br1zbf578dn6akyj7h","url":"https://jsonlines.org/","title":"JSON Lines","description":"One JSON value per line.","description_from":"page","tags":["format","json","reference"],"added":"2026-12-27T18:04:11Z","updated":"2026-12-27T18:04:11Z"}
```

So any tool can read them. Everything with a tag:

    jq -r 'select(.tags | index("essay")) | "\(.title)  \(.url)"' bookmarks/*.jsonl

A repo that NomNom sets up also has a note for AI agents, with the format and a warning not to trust text from web pages. You can edit the files by hand: NomNom merges your changes, and leaves a line it cannot read as it is. The whole format is in [docs/DATA.md](docs/DATA.md).

## Privacy

Nothing comes to us. There is no server that it could go to. [PRIVACY.md](PRIVACY.md) says what goes to GitHub, to the pages you save, and to a summary program if you use one.

## Build it

You need [Nix](https://nixos.org) with flakes. It brings Flutter, the Android SDK and everything else.

    nix run               # build and open the Linux app
    nix build .#appimage  # the Linux app as one file for other distributions
    nix develop           # a shell to work in, or use direnv

In that shell:

    flutter run -d linux
    flutter test
    (cd packages/core && dart test)
    flutter build apk
    tool/pack-extension.sh

The Mac and iPhone apps need a Mac with Xcode, and the Windows app needs Windows. GitHub Actions builds all of them on every push, and tries them out in real Chrome, on a real Mac and Windows, and in an iPhone simulator. That is also where the Mac, Windows and iPhone pictures above come from.

To change the Flutter version, run `nix flake update` and put the new version in `.flutter-version`, which is what the Windows build reads.

The docs:

| Read | For |
| --- | --- |
| [docs/SPEC.md](docs/SPEC.md) | What it does, and what is left out on purpose |
| [docs/DATA.md](docs/DATA.md) | The file format, sync and merging |
| [docs/STATES.md](docs/STATES.md) | Everything it can be in the middle of |
| [docs/GITHUB.md](docs/GITHUB.md) | Sign-in, tokens and repo setup |
| [docs/BROWSER.md](docs/BROWSER.md) | How the button talks to the app |
| [docs/DESIGN.md](docs/DESIGN.md) | Colors, type and wording. The clickable design is in `design/prototype` |
| [docs/PLAN.md](docs/PLAN.md) | What is done, and what has not been tried yet |

And in the code:

| Look in | For |
| --- | --- |
| `lib/`, `test/` | The app |
| `packages/core/` | Files, merging, sync, GitHub and the `nomnom` command, in plain Dart |
| `extension/` | The button for Chrome |
| `ios/ShareExtension/` | The iPhone's share sheet, in Swift |
| `tool/` | Scripts for icons, packing, and tests on real systems |
| `template-repo/` | What a new bookmarks repo starts with |
| `docs/pictures/` | Pictures of the real apps, with example links |
| `design/` | The design they follow, the pictures for the Chrome Web Store, and the launch video (`design/launch/film.sh`) |

## License

[MIT](LICENSE). The fonts, Gabarito and Onest, have their own license in `assets/fonts/`.

Inspired by the original Delicious.
