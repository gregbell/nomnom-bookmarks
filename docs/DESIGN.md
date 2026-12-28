# Design

Open `design/prototype/phone.html`. Add `?start=links|tags|save|link|settings|share|hello` and `&dark=true` to jump to a screen. Every exact size, icon path and spacing value is in that file. This page lists the parts to turn into a theme, and what is not drawn.

## Color

| Name | Light | Dark |
| --- | --- | --- |
| Background | `#FFFFFF` | `#17101C` |
| Well (chips, fields) | `#F4F2F8` | `#2A2032` |
| Text | `#24122E` | `#F8F3FB` |
| Quiet text | `#6A5D75` | `#B9ADC3` |
| Line | `#E9E5EF` | `#35293D` |
| Sheet | `#FFFFFF` | `#211827` |
| Text link | `#3D3BDB` | `#A9B4FF` |
| Main button | `#24122E`, white text | `#FFB627`, `#24122E` text |
| Tab bar | white, 86%, blurred | `#34293C`, 88%, blurred |
| Focus ring | `#8F86FF`, 3 px | same |

Brand: ink `#24122E`, mango `#FFB627`, tongue `#FF6F7D`. The save button is mango in both themes. Text on any tag color is always ink.

**Tag colors**, in order: `#FFBE3D` `#8FCBFF` `#B9A5FF` `#FF9088` `#7EDDB8` `#FFB3DC` `#C3E261`. A tag's color is the sum of its UTF-16 code units, mod 7, so it is the same on every device with nothing to store. The prototype's sample tags were colored by hand, so the app's colors will differ. A link's tile uses its first tag's color. Tags are stored and shown in alphabetical order, so that is the first in the alphabet, not the first one typed as in the prototype.

## Type

Gabarito for headings, tile letters and bubble names (600 to 800, slightly tight). Onest for everything else (400 to 600). Both are bundled as variable fonts in `assets/fonts`. Screen title 40, list title 17/600, body 16 to 17, small 14. Follow the system text size, and test at 200%.

## Shape and motion

- Pills, circles and big soft corners. Sheets 36 to 40, tiles about a third of their width. No drop shadows except under the floating bar and save button.
- Sheets slide up in 340 ms, messages pop in 260 ms, bubbles grow and shrink in 280 ms with a slight overshoot. Turn all of it off when the system asks for reduced motion.
- Touch targets are at least 44.
- Respect safe areas. The prototype draws a 390 × 844 phone with fixed top spacing.

## Tag bubbles

The prototype has fixed positions for 16 sample tags. The app has to work it out:

- Radius steps are 34, 43, 53 and 62, chosen by how a tag's count ranks among the user's tags, not by the raw count. Roughly the top eighth get 62, the next fifth 53, the next quarter 43, the rest 34.
- Pack largest first, each as close to the center as it fits with a 4 px gap, favoring tall over wide. When it is taller than the screen, scroll vertically.
- Order by count, then name, and lay out from the full set of tags, not the filtered one. Bubbles must not jump around when a filter changes.
- Past 60 tags, show the top 60 and a "Show all tags" button that opens a plain list.
- Bubbles have fixed sizes, so text cannot grow much inside them. When the system text size is above 130%, show the plain tag list instead.
- For screen readers, a bubble is a toggle button reading "essay, 4 links".

## Wording

Short, plain, sentence case. A button and its result use the same word: Save link, then "Link saved". The one joke is the message after saving: **"Nom nom. Link saved"**. Do not add more.

## Computer

Three columns above 1100 px: tags, links, open link. Two above 760, with the link opening in a sheet. Below that, the phone layout. Add keyboard support: `/` or Ctrl+F to search, Ctrl+N to save, arrows to move, Enter to open, Esc to close. Use Cmd on Mac.

## Not drawn yet

Design these in the same style, and show Greg pictures before moving on:

- Repo setup after sign-in: create the repo, give access, waiting, done
- No links yet
- Offline, waiting to sync, sync failed, signed out, access removed. Keep these quiet: one line near the title, details in Settings
- Fetching a title, and when it fails
- Summarizing, with Cancel, and when it fails
- Import progress and result
- Save, edit and settings on a computer, including picking the summary command (in the prototype those buttons do nothing)
- Dark mode choice: the prototype has a switch. Use System, Light, Dark, with System as the default
- "Look around first" on the welcome screen: sample links, clearly marked, that are never synced
