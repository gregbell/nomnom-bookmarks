# Spec

## Who it is for

Greg, and people like him: comfortable with GitHub, fond of the old Delicious, and keen to have their links as files that their own scripts and AI agents can read.

## What it does

**Save a link.** Paste, share or send a URL. The app fetches the page title and description. The user can change both, add tags and save. Tag suggestions come from tags already in use, with the closest matches first. Saving a URL that already exists opens the saved one for editing.

**Tags.** Lowercase, no spaces (a space or comma ends a tag). Tap one to filter, tap more to narrow. Two or more selected tags means links that have all of them. Counts update to show what is left.

**Find.** Search title, description, URL and tags as you type, on the local copy.

**Look after links.** Open, copy, edit, delete, with Undo after a save or delete.

**Summarize, only when asked.** One button on the save sheet replaces the description with a short summary made on the user's own device. Details below.

**Import.** The bookmarks HTML file that browsers, Pinboard and Delicious export. Keep dates and tags. Skip URLs already saved, and say how many were added and skipped. Pinboard and Delicious mark some links as private. If the file has any and the repo is public, or the app cannot tell, say how many before importing and ask whether to include them.

**Work offline.** Everything except fetching titles and syncing works without a connection.

**Switch GitHub accounts.** Each account has its own links on the device. Signing in with another one switches all of them, and nothing goes from one account to the other (`docs/STATES.md`).

## Ways to save

| Where | How |
| --- | --- |
| All | The + button, with the clipboard URL offered if there is one |
| Android, iPhone | The system share menu |
| Computer | `nomnom://save?url=…&title=…`, which also makes a bookmarklet possible, and `nomnom save <url>` in a terminal |
| Chrome and browsers like it | A button that opens a save sheet for the page, filled in (`docs/BROWSER.md`) |

Bookmarklet: `javascript:location.href='nomnom://save?url='+encodeURIComponent(location.href)+'&title='+encodeURIComponent(document.title)`

Any web page can trigger a `nomnom://` link, so it only ever opens the save sheet.

## Fetching title and description

- `http` and `https` only. Follow at most 5 redirects, 10 second limit, stop after 1 MB.
- Never fetch from this device or the local network: `localhost`, `.local` names, and loopback, link-local and private addresses. Any website can open a `nomnom://` link, and the fetch happens before a tap. Check the address the app is really connecting to, after DNS and after every redirect. These links can still be saved, with the host as the title.
- Title: `og:title`, then `<title>`. Description: `og:description`, then `meta[name=description]`. Decode entities, collapse whitespace, respect the page's charset.
- If it fails, the sheet still works: use the host as the title and let the user type. Never block saving.
- Strip well-known tracking parameters (`utm_*`, `fbclid`, `gclid`). Leave everything else alone.

## Summaries

Off unless the device can do it. The button is hidden when nothing is available.

| Device | Uses |
| --- | --- |
| Computer | A command the user picks in Settings: Claude Code, Ollama, or their own. The app detects which are installed |
| iPhone | Apple's on-device model, where supported (iOS 26, Apple Intelligence on) |
| Android | Nothing yet. Google's on-device kit reports usage to Google (`docs/notes/milestone-4.md`) |

- The app extracts readable text, trims it to what the model can take, and passes it on standard input. Never put page text or the URL into a shell string. Start the command with an argument list.
- Run coding agents with **all tools off**, in an empty temporary folder. A page could contain instructions meant for the agent. Check each command's current help for the right flag, and leave that agent out if it cannot be done.
- Page text must not be able to name a file on the computer. Some programs open files named in their input, whatever tools they have.
- Ask for two or three plain sentences. Limit to 60 seconds, with a Cancel button.
- The result is shown for review, marked as a summary, with Undo. It is never saved automatically.
- Tell the user, once, that Claude Code sends the page text to its provider. Ollama and the phone models do not.

## States

What the app can be in the middle of, what moves it on, and what the person sees: `docs/STATES.md`.

## Left out on purpose

Accounts, servers, following people, comments, page archives, browser history, folders, AI tagging, sharing features. Users who want to share can make their repo public.

## Later, maybe

A button for Firefox and Safari, tag rename across all links, tag bundles, longer notes in `notes/<id>.md`, a web version.

## Chosen while building

Greg asked to keep going without stopping, so the suggested answers became the behavior. Each is easy to change.

1. A damaged line that was fixed or removed on GitHub: damaged lines are compared by their exact text, the way links are compared by `id`. If this device did not touch the line, GitHub's version wins.
2. A link with no tags has a tile in the Well color, with the normal text color.
3. A link saved offline gets its real title once online, if the title is still the host that the app filled in. The description is filled in only if it is empty.
4. On import, each browser folder name becomes a tag, except the browser's own, such as "Bookmarks bar".
5. Codex is left out of the summary tools. It cannot run with all its tools off (`docs/notes/milestone-3.md`). People can still set it as their own command.
6. Android has no summaries. Google's kit keeps the text on the phone but sends usage metrics to Google, with no documented way to turn that off. That breaks the rule against analytics.
7. On an iPhone the share sheet cannot see the saved links. Sharing an address that is saved already adds the new tags and leaves the rest alone. The link reaches GitHub the next time the app opens.
8. The Mac app is not sandboxed, because it runs the summary command people choose. That rules out the Mac App Store.
9. The button for Chrome needs the app on the same computer and has no sign-in of its own. A sign-in inside the browser would keep the token outside the system keychain.

## Decided

Greg, December 28, 2026:

1. The app's source is public: https://github.com/gregbell/nomnom-bookmarks
2. License: MIT.
3. App ID: `io.github.gregbell.nomnom` on every platform. It needs no domain, and Flathub requires at least three parts.
4. New users' bookmark repos are private by default, with the choice shown on GitHub's own form.

Greg, December 29, 2026:

5. Switching GitHub accounts switches the whole set of bookmarks. Everything kept on the device belongs to one account.
6. The button for Chrome goes in the Chrome Web Store.

## Name

The full name is **NomNom Bookmarks**. Under the icon and in the sidebar it is **NomNom**. A separate bookmarking project called Omnom already exists, so do not shorten or respell the name in a way that gets closer to it. "NomNom" is also a registered US trademark for restaurant ordering software. Get legal advice before charging money.
