# Milestone 3: what was checked on Linux

December 28, 2026.

## How it was tested

- `flutter test` runs the whole app, screens included, against a stand-in GitHub that speaks HTTP (`packages/core/lib/testing/fake_github.dart`). It covers first run with and without a repo, sign-in in the browser and by code, saving, editing, deleting, undo, search, tags, import, going offline and back, being signed out by GitHub, `nomnom://` links, summaries, text at 200% on five window sizes, tap sizes, labels and contrast.
- The packaged app was run on a private display. `nomnom` opens it, and a second `nomnom 'nomnom://save?…'` fills in the sheet in the window that is already open.
- The keyring code runs against a real GNOME keyring that is missing, locked or open (`tool/test-keyring.sh`).
- Sync runs against the real GitHub with two folders editing at once (`tool/test-real-sync.sh`).

With 5,000 links: the window is there after half a second, a search takes under 20 ms, and saving takes about 0.2 seconds.

**Not checked:** a first run in the app against the real GitHub. The sign-in itself worked in milestone 1, and sync worked in milestone 2, but creating a repo from the app has only run against the stand-in. Summaries ran with stand-in programs, not with a real model.

## Summary programs and their tools

A page can contain instructions aimed at an AI tool, so a program may only be used if it runs with no tools at all. The check was to point each one at a local server and read what it really sends.

- **Claude Code: yes.** With `--tools ""`, `--strict-mcp-config` and `--safe-mode` the request says `tools: []`.
- **Ollama: yes.** `ollama run` has no tools. Models that run on Ollama's own servers are skipped, because the app promises that the text stays on the computer.

No tools is not enough. Both programs open files named in the text they are given, before the model sees it: Claude Code opens `@~/notes`, and Ollama opens paths to pictures when the model can see. A page could use that to send a file from the computer away. So NomNom swaps `@`, `/` and `\` for look-alikes on the way in and puts them back in the summary, and Claude Code also runs with `--restricted`. Checked against a local server with claude 2.1.341, December 2026.
- **Codex: no.** codex-cli 0.177.1 with everything switched off still sends an `exec` tool, and it may read every file on the computer.

## Old pages in other encodings

The `charset` package was compared with `iconv`. Its Korean table is wrong, and Big5 and KOI8 are missing. Pages in those keep the host as their title instead of getting a garbled one. Japanese, simplified Chinese and the Windows encodings are fine.

## GTK

- The file dialog ends the app if GTK's settings schemas cannot be found. The Nix package has them, and the dev shell sets them. An AppImage has to bring them or use the system's.
- The app is a single instance through D-Bus. That is what sends a second start, and any `nomnom://` link, to the open window.
