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

Three things in the app's data folder: the **current** files, the **base** (files as of the last sync, with that commit's SHA), and settings. Changes are whatever differs between current and base, so there is no separate queue to go wrong. A few thousand links fit in memory: no database is needed. Write to a temporary file, then rename.

## Sync

Runs on start, on return to the app, a few seconds after a change, and on pull-to-refresh.

1. Read the branch head. If it equals the base commit and nothing changed locally, stop.
2. Download year files whose blob SHA differs from base.
3. Merge base, current and remote (below). Save the result locally.
4. If the result differs from remote, make one commit with the remote head as parent, then move the branch **without force**.
5. If GitHub rejects the move because someone else pushed, start again from 1. Try up to 5 times with a short random wait.
6. Store the new base only after the branch has moved.

If the app is closed at any point, running sync again must be safe.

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
| Both edited the same field | Newer `updated` wins. On a tie, take the value that sorts later as text, so the order of syncing never matters |
| Tags | Merge as a set: apply both sides' additions and removals |
| `description` and `description_from` | Treat as one field |
| Unreadable remote line | Keep |

Then, if two different ids hold the same link, keep the older id, join the tags, and take title and description from the newer `updated` (same rule for ties). A merged link's `updated` is the later of the two.

## Tests to write first

Every row above, plus: a random test that two devices end with the same bytes whichever syncs first; unknown fields survive a round trip; a damaged line survives; a link added on Dec 31 local time and Jan 1 UTC goes in the UTC year; interrupted sync at each step loses nothing.
