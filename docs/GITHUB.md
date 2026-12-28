# GitHub sign-in and setup

One **GitHub App**, registered once by Greg. Users sign in and install it on their bookmarks repo only. An older-style OAuth App is not used, because its repo permission covers every repo a person has.

Facts below were checked against GitHub's docs in December 2026, unless marked **Test this first**.

## Register the app (Greg does this)

This link opens GitHub's form mostly filled in:

https://github.com/settings/apps/new?name=NomNom%20Bookmarks&description=Keeps%20your%20bookmarks%20in%20a%20GitHub%20repo%20you%20own.&url=https://nomnombookmarks.app&callback_urls[]=http://127.0.0.1:47823/callback&callback_urls[]=nomnom://auth&public=true&webhook_active=false&contents=write

1. Set the homepage to a page that exists, such as the source repo, if the domain is not bought yet.
2. Check that Repository permissions shows **Contents: Read and write**, and nothing else beyond the required Metadata: Read.
3. Leave token expiry on. Tick **Enable Device Flow**.
4. After creating it, note the client ID and generate a client secret. No private key is needed.

Do not commit the secret. Pass both values at build time with `--dart-define-from-file=secrets.json`, with `secrets.json` in `.gitignore`. Anyone can pull the secret out of a shipped app, and GitHub's guidance accepts that for native apps. PKCE protects the sign-in, not the secret. So never build anything that trusts a NomNom token as proof that a request came from the real app.

## Sign in

1. Make a random `state` and a PKCE verifier. Open the **system browser**, never an embedded one, at `https://github.com/login/oauth/authorize` with `client_id`, `redirect_uri`, `state`, `code_challenge`, `code_challenge_method=S256` and `scope=offline_access` (asks for an expiring token plus a refresh token).
2. Return to the app. Phones and Mac: `nomnom://auth`. Linux and Windows: a listener on `127.0.0.1:47823`, open only while signing in.
3. Check `state`, then POST to `https://github.com/login/oauth/access_token` with `client_id`, `client_secret`, `code`, `redirect_uri` and `code_verifier`.

**Test this first:** GitHub's GitHub App docs do not mention custom schemes such as `nomnom://`, or say whether the port is ignored for `127.0.0.1`. They do say that callback URLs must match exactly by default. Prove both callbacks work before building the sign-in screens. If port 47823 is busy, use device flow. If custom schemes fail, use an `https` link on nomnombookmarks.app that the phone hands to the app.

**Device flow** is the fallback for a computer with no browser. Show the code, open `https://github.com/login/device`, and poll no faster than GitHub says. It needs no client secret. Do not offer it by default: GitHub warns it can be used for phishing.

## Tokens

- Access token: 8 hours. Refresh token: 6 months.
- **Refreshing replaces both, and the old pair stops working at once.** Allow only one refresh at a time, and store the new pair before using it. On iPhone, the share extension and the app must not refresh separately: let only the main app refresh.
- Refreshing needs the client secret after a browser sign-in, but not after device flow. Remember which was used.
- If refresh fails for good, keep all local links and changes, and ask the user to sign in again.
- Store tokens in the system keychain: Keychain, Android Keystore, Windows Credential Manager, or Secret Service on Linux. If Linux has no Secret Service running, say so and keep the token in memory for that session. Do not write it to a file.

## First run

1. Sign in, then `GET /user`.
2. Look for an existing repo: `GET /user/installations`, then `GET /user/installations/{id}/repositories`. A repo with `nomnom.json` at its root is a match. This is what makes a second device quick. If there are several, ask.
3. If there is none, open GitHub's new-repo form, filled in:
   `https://github.com/new?owner=@me&name=bookmarks&visibility=private&template_owner=OWNER&template_name=nomnom-template`
4. Then open the install page:
   `https://github.com/apps/APP-SLUG/installations/new/permissions?suggested_target_id=USER_ID`
   Tell the user to choose **Only select repositories**, then their bookmarks repo. Without `repository_ids[]`, GitHub preselects **all** repositories. For a public repo, look up its id without a token and add `&repository_ids[]=ID`.
5. When the app is in front again, check step 2 again until the repo shows up. Offer a "Check again" button too.

The app cannot create the repo itself: that would need a much broader permission. Installing happens once per account, not per device.

If the user picked an existing repo without `nomnom.json`, offer to add the starter files, and never touch its other files. If a user gives the app many repos, use only the bookmarks one and suggest narrowing it.

## Calls

- Send `Accept: application/vnd.github+json`, `X-GitHub-Api-Version` and a `User-Agent`.
- Respect `Retry-After` and rate limit headers. Use conditional requests for the branch head.
- `401`: refresh once, then retry. `403` or `404` on the repo: access was removed, so show "NomNom can't open your bookmarks repo" with a link to fix it. Keep working locally.

## For early development

A fine-grained personal access token limited to one test repo (Contents: read and write) works with the same calls. Use it for milestone 2 so sync does not wait on sign-in. Read it from the `NOMNOM_DEV_TOKEN` environment variable, in debug builds only.
