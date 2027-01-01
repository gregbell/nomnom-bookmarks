# States

What NomNom can be in the middle of, what moves it on, and what the person sees. Every state has a way out. If you add a state or an arrow, add a row here and a test in `test/states_test.dart`.

Three rules hold everywhere:

- **Links are on this device in every state.** Nothing here can remove one. Signing out only puts them away.
- **Late answers are ignored.** Each sign-in has a number. An answer that belongs to an older number, because someone cancelled or signed out, changes nothing.
- **The list shows what is on disk.** A sync and an edit can end in any order, so the app reads the links again after either, instead of showing what one of them returned.

## Setting up

`SetupStep` in `lib/state/setup.dart`. A sign-in lives in memory only.

| State | Seen | Moves on when |
| --- | --- | --- |
| start | Continue with GitHub | A tap → browser, or code when the app has no secret, no browser opens, or the port is taken |
| browser | Finish in your browser | GitHub's answer **with this sign-in's `state`** → looking. Any other link or call is ignored. Cancel → start |
| code | Type this code on GitHub | GitHub says yes → looking. It says no, or the code runs out → start, with the reason. Cancel → start |
| looking | A spinner | See the next table. It fails → looking, with the reason, Try again and Start over |
| install | Give NomNom one repo | Check again, or coming back to the app → looks again |
| create | Make your bookmarks repo | Made, or an existing repo picked → done. Check again → looks again |
| choose | Use this repo? / Which one has your links? | A repo is tapped → done. Make a new one → create |
| done | The links | Sign out → start |

What looking finds, first match wins:

| GitHub has | Then |
| --- | --- |
| The repo this account used on this device before | done, unless it is public or somebody else's and links would join it (see Accounts) |
| Exactly one bookmarks repo, private, in this person's own account, and this account is new here | done |
| Any other bookmarks repo: public, somebody else's, or more than one | choose. Links can go there, so it takes a tap |
| No bookmarks repo, but NomNom is installed | create |
| NomNom is not installed | install |

Also:

- **Every sign-in starts empty.** Signing out, cancelling and signing in all forget the last person's name and repos.
- **A phone can close the app while the browser is open.** The answer then arrives with no sign-in waiting. The first screen says that it was interrupted.
- **Signing out** forgets the sign-in and puts the links away. If the keyring is locked, nobody is signed out and the app says so.

## Accounts

**Every GitHub account has its own links on this device, and switching accounts switches all of them.** Nothing goes from one account to another. What an account left behind, with changes that were not synced yet, is back when that account is.

| Someone | Then |
| --- | --- |
| Signs out | The first screen, and no links. They are still on this device, out of sight |
| Signs in with the same account again | The same links at once, also offline, and then a sync |
| Signs in with another account | That account's links and repo. The first account's stay put away |
| Signs in with another account by accident, because the browser was signed in as somebody else | The same, and a message says whose links these are. Until a repo is used, everything stays as it was, so Cancel is safe |
| Saves links before anyone signs in, or while signed out | They belong to nobody yet, and join the account whose repo is used next. If that repo is public or somebody else's, it takes a tap first |

A switch waits for the sync that is under way, and a sync looks up its repo only when nothing can switch any more. So one sync never sees two accounts.

## Syncing

`SyncState` in `lib/state/nom.dart`. Only one sync runs at a time. A change made meanwhile starts another one afterwards. **Whatever goes wrong, a sync ends in one of these states**, never in syncing.

| State | Why | Seen | Moves on when |
| --- | --- | --- | --- |
| off | No repo yet | Nothing, or "These are sample links" | A repo is chosen |
| syncing | | Nothing, "Syncing…" in Settings | It ends |
| idle | All the same on both sides | Nothing | A change, coming back to the app, Sync now |
| offline | GitHub cannot be reached | Offline. Changes will sync later. | By itself, after 15 seconds, then longer, up to 8 minutes |
| failed | GitHub had trouble, asked to wait, or something else answered in its place | Not synced yet. NomNom will try again. | By itself, the same way, or when GitHub said |
| signedOut | GitHub ended the sign-in | Signed out of GitHub. **Sign in** | A new sign-in |
| locked | The keyring is locked | Your keyring is locked. **Try again** | A tap |
| noAccess | The repo is gone, belongs to somebody else now, or NomNom may no longer open it | NomNom can't open your bookmarks repo. **Fix it** | Fix it looks for repos, as above |
| newer | A newer NomNom wrote the repo | Your links need a newer NomNom | An update |

What GitHub can do to the repo in the meantime:

| It was | Then |
| --- | --- |
| Renamed, or its default branch was | NomNom goes along |
| Given to another owner | noAccess. Whose repo it is has to be the person's choice |
| Deleted and made again, or its history replaced | This device's links are added to it. What is missing there was not deleted there |
| The last commits were taken back | They are put forward again, so nothing is lost. To undo something on GitHub, make a new commit |

GitHub's answers are checked before they are believed. A file has to match the hash Git gave it, because a proxy's "blocked" page in its place would look like every link had been deleted.

## Saving and editing

| While the sheet is open | Then |
| --- | --- |
| Another device changes the link | Fields left alone in the sheet keep the other device's version. Fields changed in the sheet win |
| Another device deletes the link | Save brings it back |
| Another device saves the same address | The two are joined, with all tags |
| Another app sends a link | If something was typed, the new sheet opens on top and the old one stays. If not, it is replaced |
| The disk is full | The sheet stays, and says that nothing was saved |

The button in a browser is a sheet too, with the same rules. It has a few states of its own:

| State | Seen | Moves on when |
| --- | --- | --- |
| looking | Nothing yet, for a moment | The command answers → sheet. There is no command → no app. Not a web page → cannot be saved |
| sheet | New link, or Edit link | Save → saved. It fails → sheet, with the reason and everything that was typed |
| saved | Nom nom. Link saved | It closes by itself |
| no app | Open NomNom once | Opening the app, then another click |
| cannot be saved, or update NomNom | The reason | It is closed |

A click outside closes it and drops what was typed. Browsers do that to every such window.

## Titles to find later

A link saved without its page keeps the host as its title, and its `id` goes on a list in `settings.json`. After each sync NomNom reads those pages.

| The page | Then |
| --- | --- |
| Can be read | Its title is filled in, and the link leaves the list |
| Cannot be read | Tried again after each sync, for a week |
| Was being read when the app closed, three times | Left alone. A page that takes the app down must not do so at every start |

The Android share screen and the iPhone share sheet add to the same list, so it is always changed on disk, under the lock.
