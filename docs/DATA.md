# Data format and sync

The files are the product. Someone should be able to delete the app and still have a tidy, useful set of bookmarks.

## A bookmarks repo

```
README.md             for people
AGENTS.md             for AI agents: format, and a warning about untrusted text
nomnom.json           {"format":1}, also how the app recognizes the repo
bookmarks/2026.jsonl  one link per line, one file per year added (UTC)
```

`template-repo/` is the starting point for a new repo, and `docs/example/2026.jsonl` is a filled-in file. The two AI-facing files matter: easy reading by agents is a main reason this app exists.

## One link

```json
{"id":"01mawas8br1zbf578dn6akyj7h","url":"https://jsonlines.org/","title":"JSON Lines","description":"One JSON value per line.","description_from":"page","tags":["format","json","reference"],"added":"2026-12-27T18:04:11Z","updated":"2026-12-27T18:04:11Z"}
```

| Field | Rules |
| --- | --- |
| `id` | Lowercase ULID. Never changes |
| `url` | As saved, minus tracking parameters |
| `title` | Never empty |
| `description` | May be `""` |
| `description_from` | `page`, `user` or `summary` |
| `tags` | Sorted, unique, lowercase |
| `added` | UTC, whole seconds. Decides which year's file it is in, so it never changes |
| `updated` | UTC, whole seconds |

Writing rules, so diffs stay small and two devices produce identical bytes:

- UTF-8, `\n` endings, newline at the end of the file, no spaces outside strings, keys in the order above
- Lines sorted by `added`, then `id`. New links land at the bottom
- Unknown fields are kept, after the known ones, in the order they were read
- A line that cannot be parsed is kept exactly as is, in place after the previous good line. Show a quiet note in Settings
- If `nomnom.json` has a higher `format` than the app knows, open read-only and ask the user to update

**Same link?** Compare lowercase scheme and host, no default port, no fragment unless it starts with `#!` or `#/`, no trailing slash on the bare host. Treat `http` and `https` as the same. Use this only for comparing. Store what the user saved.

## On the device

Three things for each GitHub account, in a folder of its own: the **current** files, the **base** (files as of the last sync, with that commit's SHA), and settings. Changes are whatever differs between current and base, so there is no separate queue to go wrong. A few thousand links fit in memory: no database is needed. Write to a temporary file, then rename.

Current and base sometimes have to change together (step 4 below). Write both to a new folder, then rename one small file that says which folder is in use. A crash leaves either the old pair or the new pair, never one of each.

```
settings.json                what belongs to the device, and which account is in use
accounts/719/                one account, by its GitHub number, because names can change
  settings.json              its name and repo
  state                      which numbered folder is in use
  12/current/2026.jsonl
  12/base/2026.jsonl
accounts/none/               links saved while nobody is signed in
```

Links of different accounts never mix. Switching is one change to `settings.json`. Links in `none` join the next account that uses a repo: the folder is renamed to that account's, or moved into it and then merged by the rules below. The rename comes first, so if the app is closed halfway, they are that account's already and nobody else can get them.

The first versions had one set of links, without an account. Those move to `accounts/@greg/`, after the owner of their repo, and get the number when that person signs in again.

**Two programs use this folder:** the app and the `nomnom` command. Two operating system file locks keep them from undoing each other's work. The system releases a lock if its program dies.

- **Files lock.** Hold it for every change: take the lock, read the files again, change them, write, let go. Never hold it during a network call, so saving a link never waits for GitHub.
- **Sync lock.** Hold it for a whole sync, and for anything else that uses the GitHub sign-in, so only one program refreshes the token. Switching accounts takes it too, and a sync looks up its repo after it has the lock. That way no sync sees the links of one account and the repo of another. Whatever a sync starts has the lock already and does not wait for itself.

After each change a program also writes a file called `changed`. The app watches it, so a link saved in a terminal shows up in the open window.

### The iPhone's inbox

The iPhone's share sheet is a separate program and cannot open the app's folder. A tap on Save writes one JSON file to `inbox/` in a folder that both can open, with `url`, `title`, `description`, `description_from`, `tags` and `added`. The app moves it into the links when it starts or comes back to the front, and deletes the file only after the link is on disk. A file it cannot read stays. If the address is saved already, only new tags are added, because the person did not see what was there. `tags.json` next to it holds the names of the tags in use, for suggestions.

## Sync

Runs on start, on return to the app, a few seconds after a change, and on pull-to-refresh.

1. Take the sync lock. If another sync has it, stop and try again a few seconds later.
2. Read the branch head. If it equals the base commit and nothing changed locally, stop. If the head is older than the base commit, move the branch forward to the base commit, without force, and go on from there: GitHub answered from a copy that is a moment behind, or somebody took the last commits back. If the two went different ways, forget the base: this is another repo, a repo made again, or a rewritten history. Then nothing counts as deleted, and both sides' links are kept.
3. Download year files whose blob SHA differs from base. Check each one against its SHA. Anything else in its place, such as a proxy's "blocked" page, would look like every link had been deleted.
4. Take the files lock. Merge base, current and remote (below). Save the merge as current, and the remote files with their commit SHA as the new base, **together**. Let go of the files lock.
5. If the merge differs from remote, make one commit with the remote head as parent. Store its SHA as `pushing`, then move the branch **without force**.
6. If GitHub rejects the move because someone else pushed, clear `pushing` and start again from 2. Try up to 5 times with a short random wait.
7. Once the branch has moved, the commit that was pushed becomes the base. Clear `pushing`. If current changed in the meantime, sync again.

If the app is closed at any point, running sync again must be safe.

**Why the base moves in step 4 and not after the push.** The base is what this device last saw on GitHub. Say a laptop merges in a link from a phone, then loses its connection before pushing. If the base stayed old, that link would look like one the laptop had added. When the phone deletes it, the laptop would add it back.

**Why `pushing` is stored.** GitHub can move the branch and the reply can still get lost. If `pushing` is set when a sync starts, ask GitHub whether the branch contains that commit. If it does, that commit is the base. If the head is older than that commit, move the branch to it, which does nothing when that was done before, and it is the base. Only when the two went different ways, clear it and carry on. Clearing it too early makes this device take its own links for somebody else's, and one that was deleted since then comes back.

Use GitHub's Git Data endpoints (ref, commit, tree, blob), so one sync is one commit even when it touches several files. Commit messages: `Save JSON Lines`, `Edit JSON Lines`, `Delete JSON Lines`, or `Update 14 links`. Users may also edit by hand or with an agent, so expect changes from outside.

## Merge rules

Compare each link by `id` in base, current and remote.

| Situation | Result |
| --- | --- |
| Changed on one side only | Take that side |
| Added on either side | Keep |
| Deleted on one side, untouched on the other | Delete |
| Deleted on one side, edited on the other | Keep the edited one |
| Both edited different fields | Take both changes |
| Both edited the same field | Newer `updated` wins. On a tie, take the value that sorts later as text, so it does not matter which of two devices syncs first |
| Tags | Merge as a set: apply both sides' additions and removals |
| `description` and `description_from` | Treat as one field |
| Unreadable remote line | Keep |

Then, if two different ids hold the same link, keep the older id, join the tags, and take title and description from the newer `updated` (same rule for ties). A merged link's `updated` is the later of the two.

## Tests to write first

Every row above, plus: a random test that two devices end with the same bytes whichever syncs first; unknown fields survive a round trip; a damaged line survives; a link added on Dec 31 local time and Jan 1 UTC goes in the UTC year; interrupted sync at each step loses nothing.

Also:

- Interrupt a sync at each step, delete a link on another device, then sync again: the link stays deleted. Include the case where the branch moved but the reply was lost.
- Two programs saving at the same moment keep both links.
- A link saved while a sync is waiting for GitHub is kept, and goes out with the next one.
- Two syncs started together refresh the token once.
