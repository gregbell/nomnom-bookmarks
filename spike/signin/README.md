# Sign-in test

Finds out which callbacks GitHub accepts for a GitHub App. Needs Greg once, because only he can register the app.

1. Register the app with the link in `docs/GITHUB.md`. Use `https://github.com/gregbell/nomnom-bookmarks` as the homepage. Tick **Enable Device Flow**, and check that Contents is **Read and write**.
2. Generate a client secret. Put it and the client ID in `secrets.json` at the top of the repo. Git ignores that file.

       {"GITHUB_CLIENT_ID": "...", "GITHUB_CLIENT_SECRET": "..."}

3. Run it, and press Authorize when the browser asks. For the second test, let the browser open the link in "NomNom sign-in test".

       cd spike/signin
       nix develop --command dart pub get
       nix develop --command nix shell nixpkgs#desktop-file-utils --command dart signin.dart

It tries `127.0.0.1` on the registered port, `nomnom://auth`, and `127.0.0.1` on a port that is not registered. It also checks that refreshing kills the old token. It never prints or saves a token, and it revokes the ones it gets.

`self-test.sh` runs the same script against a small fake GitHub. That checks the script, not GitHub.
