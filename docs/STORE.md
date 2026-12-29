# The Chrome Web Store

Everything for the listing of the button (`docs/BROWSER.md`), ready to paste. Checked against Google's docs on December 29, 2026. Google's docs do not list the choices in every menu, so names marked with * can differ a little on the form.

## Order

The button is useless without the app, and Google's reviewers have to be able to try it. So the app needs a release first, and the app has to know the button's ID before that.

1. **Greg:** open a developer account at https://chrome.google.com/webstore/devconsole. It costs US$5, once, and needs two-step sign-in. **The email address is shown on the listing and can never be changed**, so use one that may be public.
2. **Greg:** `tool/pack-extension.sh store`, then **New item** and upload `NomNom-chrome-store.zip`. Do not submit it yet.
3. The store gives the button its ID. On the **Package** page, choose **View public key**. Put the key, without line breaks, in `key` in `extension/manifest.json`, and the new ID in `extensionId` in `packages/core/lib/src/browser.dart` and in `windows/runner/nomnom-browser.json`. A test checks that the three agree.
4. Release the app (`docs/notes/milestone-6.md`).
5. **Greg:** fill in the form with what is below, and submit. Untick publishing right after the review, to choose the moment. After approval there are 30 days to publish.
6. Point `buttonPage` in `lib/ui/settings_sheet.dart` and the README to the store.

A review takes a few days, sometimes weeks. For an update, raise the version in `pubspec.yaml` and `extension/manifest.json`, and upload a new package. The store's package never has the `key` line: it is refused on a first upload.

## Store listing

**Title and summary** come from the manifest.

**Description**

> Save the page you are on, with tags, in your own bookmarks.
>
> Click the button and a small sheet opens, with the page's title and description filled in. Change what you like, add tags and save. Tags you already use are suggested as you type. If you saved the page before, you see your saved link and can change it.
>
> YOUR BOOKMARKS ARE YOURS
> NomNom keeps them as plain text files in a GitHub repo that you own, private unless you decide otherwise. There is no NomNom account and no NomNom server.
>
> WHAT YOU NEED
> The free NomNom app for Linux, Mac or Windows, on the same computer. Open it once, and the button works: https://github.com/gregbell/nomnom-bookmarks#install
> You can use it without signing in to GitHub. Then your links stay on your computer.
>
> WHAT IT CAN SEE
> Only the page you are on, and only when you click. It cannot see your other tabs or your history, and it makes no network connections. It hands the link to the NomNom app and that is all.
>
> Free and open source, under the MIT license.

| Field | Value |
| --- | --- |
| Category | Tools* (under Productivity) |
| Language | English (United States) |
| Icon | `extension/icons/128.png` |
| Screenshots, in this order | `design/store/1-save.png`, `2-suggestions.png`, `3-edit-dark.png`, `4-app.png` |
| Small promo tile | `design/store/tile.png` |
| Marquee promo tile | `design/store/marquee.png` |
| Homepage URL | `https://github.com/gregbell/nomnom-bookmarks` |
| Support URL | `https://github.com/gregbell/nomnom-bookmarks/issues` |
| Mature content | No |

## Privacy

**Single purpose**

> Save the current page, with a title, description and tags, to the person's own NomNom bookmarks.

**Why each permission**

| Permission | Reason |
| --- | --- |
| `activeTab` | When the person clicks the button, it reads the address of the current tab, to fill in the save sheet. It has no access to any page before a click, or to other tabs. |
| `scripting` | After a click, it runs one small function from the package in the current tab, to read the page's title and description for the save sheet. |
| `nativeMessaging` | Bookmarks are kept by the NomNom app on the same computer. The button asks the app whether the page is saved already and which tags are in use, and gives it the link to save. |

**Remote code:** no. All code is in the package, and its content security policy blocks every connection.

**Data usage.** Google counts data as handled even when it never leaves the computer, so tick:

- **Web history***: the address of the page that is being saved
- **Website content***: its title and description

Leave the rest empty. Then tick all the statements: the data is not sold or transferred, not used for anything but the single purpose, and not used for credit or lending.

**Privacy policy:** `https://github.com/gregbell/nomnom-bookmarks/blob/main/PRIVACY.md`

## Test instructions

> The extension works together with a free desktop app. No account or password is needed.
>
> 1. Download the app from https://github.com/gregbell/nomnom-bookmarks/releases/latest. Windows: unpack NomNom-windows.zip and open nomnom-app.exe. If Windows warns about an unknown publisher, choose More info, then Run anyway. Mac: NomNom-mac.zip. Linux: NomNom-x86_64.AppImage.
> 2. In the app, choose "Look around first". You do not need to sign in to GitHub.
> 3. In Chrome, open any web page and click the extension. The save sheet opens, filled in. Add a tag and choose Save link.
> 4. The link is now in the app's window. Click the extension on the same page again to edit the saved link.
>
> Without the app, the extension explains how to get it.

## Distribution

Public, all regions, free. In the account's settings Google asks every developer whether they are a **trader**, for EU law. That is for Greg to judge: the choice for someone who acts outside their trade or business is non-trader. A trader's name, address and phone number are shown.

## What could get it refused

Google does not allow extensions whose only purpose is to open another app. Ours does its work in the browser: it reads the page, shows the saved version, suggests tags and edits. The description and the pictures say so. If a reviewer still objects, answer with the test instructions and the video of the button.
