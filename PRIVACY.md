# Privacy

This covers the NomNom Bookmarks app and the NomNom button for Chrome. In effect from December 29, 2026.

**Your bookmarks are yours. The makers of NomNom never receive them, or anything else about you.** There is no NomNom server and no NomNom account. There are no analytics, no crash reports and no ads.

## The button for Chrome

- It does nothing until you click it. Then it reads the address, title and description of the page in that tab, to fill in the save sheet.
- It hands what is in the sheet to the NomNom app on the same computer. The app answers with your saved version of that page, if there is one, and the names of your tags.
- It makes no network connections, keeps nothing in the browser, and cannot see other tabs or your history.
- Nothing is saved until you choose Save.

## The app

- **On your device** it keeps your bookmarks: address, title, description, tags and dates. It never keeps the text of a page.
- **GitHub** gets your bookmarks when you sign in, in a repo that you own and choose. A repo that NomNom makes for you is private. GitHub's own [privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) applies there.
- **Your GitHub sign-in** is kept in your system's keychain and is sent to GitHub only. On a Linux computer without a keychain it is forgotten when the app closes.
- **The page you add** is opened by the app to read its title and description, like a browser would. Its website can see that visit. Pages that you save with the button are not opened again.
- **Summaries** are made only when you ask. The page's text goes to the program that you picked in Settings. Ollama and Apple's model work on your device. Claude Code sends the text to Anthropic, and the app says so first. A command of your own does what you made it do.

## Sharing

NomNom does not sell, share or transfer your data, and does not use it for anything but saving and showing your bookmarks. If you make your repo public, anyone can read your bookmarks.

The use of information received from Google APIs will adhere to the [Chrome Web Store User Data Policy](https://developer.chrome.com/docs/webstore/program-policies/user-data-faq), including the Limited Use requirements.

## Removing your data

Delete links in the app, or delete the repo on GitHub. Signing out puts your bookmarks away on that device, but does not delete them. To remove everything there, sign out, uninstall the app and delete its data folder:

| System | Folder |
| --- | --- |
| Linux | `~/.local/share/nomnom-bookmarks` |
| Mac | `~/Library/Application Support/NomNom Bookmarks` |
| Windows | `%APPDATA%\NomNom Bookmarks` |
| Android, iPhone | Uninstalling removes it |

You can take away NomNom's access to GitHub at any time in [your GitHub settings](https://github.com/settings/installations).

## Questions

Open an [issue](https://github.com/gregbell/nomnom-bookmarks/issues). Changes to this page are in its [history](https://github.com/gregbell/nomnom-bookmarks/commits/main/PRIVACY.md).
