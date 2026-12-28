# Spec

## Who it is for

Greg, and people like him: comfortable with GitHub, fond of the old Delicious, and keen to have their links as files that their own scripts and AI agents can read.

## What it does

**Save a link.** Paste, share or send a URL. The app fetches the page title and description. The user can change both, add tags and save. Tag suggestions come from tags already in use, with the closest matches first. Saving a URL that already exists opens the saved one for editing.

**Tags.** Lowercase, no spaces (a space or comma ends a tag). Tap one to filter, tap more to narrow. Two or more selected tags means links that have all of them. Counts update to show what is left.

**Find.** Search title, description, URL and tags as you type, on the local copy.

**Look after links.** Open, copy, edit, delete, with Undo after a save or delete.

**Summarize, only when asked.** One button on the save sheet replaces the description with a short summary made on the user's own device. Details below.

**Import.** The bookmarks HTML file that browsers, Pinboard and Delicious export. Keep dates and tags. Skip URLs already saved, and say how many were added and skipped.

**Work offline.** Everything except fetching titles and syncing works without a connection.

## Ways to save

| Where | How |
| --- | --- |
| All | The + button, with the clipboard URL offered if there is one |
| Android, iPhone | The system share menu |
| Computer | `nomnom://save?url=…&title=…`, which also makes a bookmarklet possible, and `nomnom save <url>` in a terminal |

Bookmarklet: `javascript:location.href='nomnom://save?url='+encodeURIComponent(location.href)+'&title='+encodeURIComponent(document.title)`

Any web page can trigger a `nomnom://` link, so it only ever opens the save sheet.

## Fetching title and description

- `http` and `https` only. Follow at most 5 redirects, 10 second limit, stop after 1 MB.
- Title: `og:title`, then `<title>`. Description: `og:description`, then `meta[name=description]`. Decode entities, collapse whitespace, respect the page's charset.
- If it fails, the sheet still works: use the host as the title and let the user type. Never block saving.
- Strip well-known tracking parameters (`utm_*`, `fbclid`, `gclid`). Leave everything else alone.

## Summaries

Off unless the device can do it. The button is hidden when nothing is available.

| Device | Uses |
| --- | --- |
| Computer | A command the user picks in Settings: Claude Code, Codex, Ollama, or their own. The app detects which are installed |
| iPhone | Apple's on-device model, where supported |
| Android | Google's on-device model (ML Kit GenAI), where supported |

- The app extracts readable text, trims it to what the model can take, and passes it on standard input. Never put page text or the URL into a shell string. Start the command with an argument list.
- Run coding agents with **all tools off**, in an empty temporary folder. A page could contain instructions meant for the agent. Check each command's current help for the right flag, and leave that agent out if it cannot be done.
- Ask for two or three plain sentences. Limit to 60 seconds, with a Cancel button.
- The result is shown for review, marked as a summary, with Undo. It is never saved automatically.
- Tell the user, once, that Claude Code and Codex send the page text to their provider. Ollama and the phone models do not.

## Left out on purpose

Accounts, servers, following people, comments, page archives, browser history, folders, AI tagging, sharing features. Users who want to share can make their repo public.

## Later, maybe

Browser extension, tag rename across all links, tag bundles, longer notes in `notes/<id>.md`, a web version.

## Open questions for Greg

1. Is the app's source public? Suggested: yes. The audience will want to read it, and GitHub's Mac build machines are free for public repos.
2. License? Suggested: MIT.
3. App ID? Suggested: `app.nomnombookmarks`, after buying nomnombookmarks.app. It is painful to change once the app is in a store.
4. Are new users' bookmark repos private or public by default? Suggested: private, with the choice shown on GitHub's own form.

## Name

The full name is **NomNom Bookmarks**. Under the icon and in the sidebar it is **NomNom**. A separate bookmarking project called Omnom already exists, so do not shorten or respell the name in a way that gets closer to it. "NomNom" is also a registered US trademark for restaurant ordering software. Get legal advice before charging money.
