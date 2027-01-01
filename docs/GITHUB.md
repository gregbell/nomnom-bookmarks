# GitHub sign-in and setup

One **GitHub App**, registered once by Greg. Users sign in and install it on their bookmarks repo only. An older-style OAuth App is not used, because its repo permission covers every repo a person has.

Facts below were checked against GitHub's docs in December 2026, unless marked **Test this first**.

## Register the app

Done on December 28, 2026: https://github.com/apps/nomnom-bookmarks. To do it again, this link opens GitHub's form partly filled in:

https://github.com/settings/apps/new?name=NomNom%20Bookmarks&description=Keeps%20your%20bookmarks%20in%20a%20GitHub%20repo%20you%20own.&url=https://github.com/gregbell/nomnom-bookmarks&callback_urls[]=http://127.0.0.1:47823/callback&callback_urls[]=nomnom://auth&public=true&webhook_active=false&contents=write

1. The homepage is the source repo.
2. The link does not fill in the redirect URIs. Add both by hand, without wildcard matching: `http://127.0.0.1:47823/callback` and `nomnom://auth`.
3. Repository permissions: **Contents: Read and write** and **Repository creation: write**, plus the required Metadata: Read. Not **Administration**: it can create repos too, but also delete them, make them public and add people.
4. Leave token expiry on. Tick **Enable Device Flow**. Webhook off. Any account can install it.
5. After creating it, note the client ID and generate a client secret.
6. GitHub wants a private key to exist before anyone can install the app. NomNom never uses it. Generate one and delete the downloaded file. Never put it in the repo or the app: whoever has it can act as NomNom on every account that installed it.

Do not commit the secret. Pass both values at build time with `--dart-define-from-file=secrets.json`, with `secrets.json` in `.gitignore`. Anyone can pull the secret out of a shipped app, and GitHub's guidance accepts that for native apps. PKCE protects the sign-in, not the secret. So never build anything that trusts a NomNom token as proof that a request came from the real app.

## Sign in

1. Make a random `state` and a PKCE verifier. Open the **system browser**, never an embedded one, at `https://github.com/login/oauth/authorize` with `client_id`, `redirect_uri`, `state`, `code_challenge`, `code_challenge_method=S256` and `scope=offline_access` (asks for an expiring token plus a refresh token).
2. Return to the app. Phones and Mac: `nomnom://auth`. Linux and Windows: a listener on `127.0.0.1:47823`, open only while signing in.
3. Check `state`. Ignore an answer with another one and keep waiting: any web page can call the listener or open a `nomnom://auth` link. Then POST to `https://github.com/login/oauth/access_token` with `client_id`, `client_secret`, `code`, `redirect_uri` and `code_verifier`.

Both callbacks were proven against the real GitHub on December 28, 2026 (`docs/notes/milestone-1.md`). The port has to match the registered one, so if 47823 is busy, use device flow.

**Device flow** is the fallback for a computer with no browser. Show the code, open `https://github.com/login/device`, and poll no faster than GitHub says. It needs no client secret. It is also what a build without the secret uses, so anyone can build the app from source. Do not offer it by default: GitHub warns it can be used for phishing.

## Tokens

- Access token: 8 hours. Refresh token: 6 months.
- **Refreshing replaces both, and the old pair stops working at once.** Allow only one refresh at a time, and store the new pair before using it. If the keychain refuses the new pair, keep it in memory, use it, and offer it again each time it is needed: the pair in the keychain is over by then. The app and the `nomnom` command share one sign-in, so hold the sync lock (`docs/DATA.md`) and read the stored tokens again first: the other program may have just refreshed them. On iPhone, the share extension and the app must not refresh separately: let only the main app refresh.
- Refreshing needs the client secret after a browser sign-in, but not after device flow. Remember which was used.
- If refresh fails for good, keep all local links and changes, and ask the user to sign in again.
- Store tokens in the system keychain: Keychain, Android Keystore, Windows Credential Manager, or Secret Service on Linux. If Linux has no Secret Service running, say so and keep the token in memory for that session. Do not write it to a file. `flutter_secure_storage` crashes the app when there is no Secret Service, so ask D-Bus first, and give up after a while if a locked keyring never answers (`docs/notes/milestone-1.md`).

## First run

1. Sign in, then `GET /user`.
2. Look for an existing repo: `GET /user/installations`, then `GET /user/installations/{id}/repositories`. A repo with `nomnom.json` at its root is a match, unless that file names another app (`"app":"notes"`). Those belong to other NomNom apps: they are not offered, and a sync never writes to one. Bookmarks itself writes no name. This is what makes a second device quick. If there are several, ask.
3. If there is none, open the install page:
   `https://github.com/apps/APP-SLUG/installations/new/permissions?suggested_target_id=USER_ID`
   Tell the user to choose **Only select repositories**, then their bookmarks repo if they have one. Without `repository_ids[]`, GitHub preselects **all** repositories. For a public repo, look up its id without a token and add `&repository_ids[]=ID`.
4. When the app is in front again, check step 2 again. Offer a "Check again" button too.
5. If it is installed but there is still no bookmarks repo, offer to create one: private, named `bookmarks`, from the template (`POST /repos/OWNER/nomnom-template/generate`). Show the name and that it is private, and wait for a tap. GitHub gives the app access to repos it creates.

**Test this first:** can someone who has no repos install the app with **Only select repositories**? GitHub's docs do not say. If not, or if creating fails, fall back to GitHub's new-repo form before the install page:
`https://github.com/new?owner=@me&name=bookmarks&visibility=private&template_owner=OWNER&template_name=nomnom-template`

Installing happens once per account, not per device.

If the user picked an existing repo without `nomnom.json`, offer to add the starter files, and never touch its other files. If a user gives the app many repos, use only the bookmarks one and suggest narrowing it.

## Calls

- Send `Accept: application/vnd.github+json`, `X-GitHub-Api-Version` and a `User-Agent`.
- Respect `Retry-After` and rate limit headers. A `403` can be a rate limit too, sometimes only in its words, so look for that before taking it for missing access. `x-ratelimit-reset` is by GitHub's clock: compare it with the `Date` of the answer, never with this device's clock. Use conditional requests for the branch head.
- `401`: refresh once, then retry. `403` or `404` on the repo: access was removed, so show "NomNom can't open your bookmarks repo" with a link to fix it. Keep working locally.

## For early development

A fine-grained personal access token limited to one test repo (Contents: read and write) works with the same calls. Use it for milestone 2 so sync does not wait on sign-in. Read it from the `NOMNOM_DEV_TOKEN` environment variable, in debug builds only.
