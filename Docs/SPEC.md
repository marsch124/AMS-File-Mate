# AMS File Mate — specification

Version 0.3.1 (4), 16 December 2026. Mac only.

## What it is

A layer on top of the folders of iCloud Drive. The files stay where they are; the app never copies them.
On top of the files it gives: Apple's own tags, groups (lists across folders), a note per file, and links from a file
to other things. It also does plain file work: open, show in Finder, rename, move, remove (to the Trash).

It started as an idea for a DEVONthink-like library ("AMS Library"). That idea was dropped on 16 Dec 2026 in favour
of this layer.

## Where things are kept

| What | Where | Follows to other devices |
|---|---|---|
| The files | Where they already are in iCloud Drive (`~/Library/Mobile Documents/com~apple~CloudDocs`) | Yes (iCloud) |
| Tags | On each file, as Apple's own tags (the same Finder and the Files app show) | Yes (iCloud) |
| Groups, notes, links, recent | `iCloud Drive/AMS File Mate/library.json` | Yes (iCloud) |
| Safety copies of library.json | `~/Library/Application Support/AMS File Mate/Safety copies/`, one per day, last 14 | No |
| The Mac's pointers to files (to find a file again after a rename or move in Finder) | `~/Library/Application Support/AMS File Mate/bookmarks.plist` | No |
| Settings (Finder key on/off, Settings tab, `viewMode`, `noteInFinder`, `tidyOn`/`tidyDay`/`tidyHour`) | The app's own defaults | No |
| Inbox files you chose to keep in Downloads | The app's own defaults (`inboxKept`, last 500; the demo uses `demoInboxKept`) | No |
| Folders you moved to last (Move to, Put away in a recent folder) | The app's own defaults (with the last used chips) | No |
| A note's Finder comment (since 0.3) | On the file itself (Finder's Get Info comment) | Yes (iCloud) |
| Last used tags, groups and links (the chips in Details) | The app's own defaults (`recentTags`, `recentGroups`, `recentLinks`); the demo copy uses its own suite `com.schabbauer.AMSFileMate.demo`, emptied at each start | No |

The folder `AMS File Mate` in iCloud Drive is not shown in the app's lists, and nothing can be moved into it.

**Desktop and Documents.** When they are kept in iCloud, `iCloud Drive/Desktop` and `iCloud Drive/Documents` are links
to `~/Desktop` and `~/Documents`. The app treats them as folders of iCloud Drive: a file Finder gives as
`~/Documents/x.pdf` is `Documents/x.pdf` here, and tags and search look in both places. The two link folders can be
opened but never renamed, moved or removed in the app.

### library.json (format 2 since 0.3)

- `format`: 2 (0.1 and 0.2 wrote 1). 0.3 always writes at least 2, so 0.2 sees a newer file and never overwrites it.
- New in 2: a record has `pinned` (date pinned, or none) and `due` (date, or none); a group has `parent` (the group it
  sits in), `archived`, `note` and `cover` (a record id); the library has `searches` (kept searches: `id`, `name`,
  `words`, `filter`, `changed`, `removed`) and `rules` (automatic tags: `id`, `folder`, `tag`, `made`, `changed`,
  `removed`). Searches and rules are joined between Macs like groups (newer `changed` wins).
- `files`: records, each `id`, `path` (inside iCloud Drive, no leading slash), `note`, `links`, `lastUsed`, `changed`,
  `removed`.
- `groups`: each `id`, `name`, `colour` (a palette name), `symbol` (SF Symbol name), `files` (record ids in the order
  added), `changed`, `removed`.
- A link: `id`, `kind` (`file`, `folder`, `web`, `app`), `target` (path inside iCloud Drive, or the whole address), `title`.
- Reading is tolerant: a missing or odd field gets its default; unknown fields are ignored.
- A file made by a **newer** format is never written by this version: a red band says so and nothing is saved.
- A file that cannot be understood is copied to `library damaged <time>.json` beside it; the app starts empty and says so.
- A file that is there but cannot be read at all (still coming from iCloud, or the copy could not be made) is never
  written over: a red band says so, nothing is saved, and the app tries again when it comes to the front.
- A record with no proper path (empty, starting with `/`, or with `..`) is dropped when reading, and Rename, Move and
  Remove refuse an empty path, so nothing can ever act on iCloud Drive itself.

### Two Macs

- Every save first checks whether the file changed on disk since this Mac last read or wrote it. If so, the other
  copy is joined in, record by record and group by group: the newer `changed` wins.
- The same file noted on both Macs before they met becomes one record (newer note, both sets of links).
- A removed file or group stays in the file as a mark (`removed`), so an older copy does not bring it back.
- iCloud conflict copies of library.json are joined in the same way; the joined file is written first and only then
  are the copies cleared. A copy that cannot be read is left alone.
- When the app comes to the front it reads the file again if it changed.

## The window

Side list (⌘1–⌘7): Start, Folders, Tags, Groups, Recent, Inbox (with the number of new files), Settings. Version line at the bottom of the side list.
Search field on top (⌘F; Esc clears; the Clear button shows "esc").

### Keys (every button shows its key in grey inside it)

| Where | Button | Key |
|---|---|---|
| Everywhere in the window | Side list pages | ⌘1–⌘7 |
| | Undo the last change (Edit › Undo; in a text box it undoes typing first) | ⌘Z |
| | Search | ⌘F |
| | New group (menu File › New Group; off while a sheet is open) | ⌘N |
| Start | All N tags | ⌘3 (same as the side list) |
| Folders | Up (to the folder above; not at the top) | ⌘↑ |
| | Show folder in Finder | ⌥⌘R |
| Tags page | Read tags again | ⌘R |
| | Find a tag (search box) | ⌥⌘F |
| A tag's page / a group's page | All tags / All groups | ⌘[ |
| A group's page | Edit group | ⌥⌘E |
| | Add files | ⇧⌘A |
| Groups page | Find a group (search box) | ⌥⌘F |
| Selected files (buttons above a list) | Details | ⌘I |
| | Open | ↩ (and double-click) |
| | Show in Finder | ⇧⌘R |
| | Rename (one file) | ⌘E |
| | Move | ⇧⌘M |
| | Take out of group (on a group page) | ⌥⌘⌫ |
| | Remove | ⌘⌫ (asks first) |
| Details / panel | + Tag, + Group, + Link | ⌘T, ⌘G, ⌘L |
| | Note (puts the cursor in the note) | ⌘N |
| | Last used tags / groups / links | ⌥⌘1–5 / ⌃⌘1–5 / ⌃⌥⌘1–5 |
| | Cancel / Save | Esc / ⌘↩ |
| Lists (folder, tag, group, search) | Show all (clear the filter) | ⌥⌘0 |
| | List / Pictures / Months | ⌥⌘1 / ⌥⌘2 / ⌥⌘3 |
| | Quick Look the selected files | space |
| | Pin / unpin | ⌘P |
| | Download from iCloud | ⌃⌘D |
| Search | Keep as a tile | ⌘S |
| Folders | Make a group of this folder | ⌥⌘G |
| | Automatic tag for this folder | ⌥⌘T |
| A tag's page | Name and colour | ⌥⌘E |
| Groups page | Show archived | ⌥⌘A |
| Menu Group (on a group's page) | Combine PDFs / Email / Zip | ⌃⌥⌘P / ⌃⌥⌘E / ⌃⌥⌘Z |
| Inbox | Put away / Keep in Downloads / Look again | ⇧⌘M / ⌥⌘K / ⌘R |
| Details / panel (one file) | Open link 1–5 / Remove link 1–5 | ⇧⌘1–5 / ⇧⌥⌘1–5 |
| | Tick box in the note / Dictate | ⌘K / ⇧⌘D |
| | Due date | ⇧⌘U |
| | PARAGON task / Copy link | ⇧⌘P / ⇧⌘C |
| | Safari page (in the + Link boxes) | ⌥⌘S |
| Rename | Today's date in front / the day the file was made | ⌘D / ⇧⌘D |
| Group editor | Find a picture | ⌥⌘F |
| | Remove this group | ⌘⌫ (asks first) |
| | Tick box in the note | ⌘K |
| | Cancel / Save (↩ is a new line in the note since 0.3) | Esc / ⌘↩ |
| Rename | Cancel / Save | Esc / ↩ |
| Panel message | Open System Settings / Close | ⌘O / Esc |

⌥ plus a number is never used: on a Swedish keyboard ⌥2 types @ and ⌥7 types |. ⌃ plus a number alone is left to
the Mac (it can switch desktops). ⇧⌘3/4/5 are the Mac's screenshot keys and are not used. The right-click menus show no
keys (their shortcuts would otherwise act on rows that are not selected).

### Start
- Groups as coloured tiles (name, picture, number of files); button New group (⌘N). With 2 or more groups: a search
  box "Find a group" — only tiles whose name has every typed word stay ("No group has that name." when none).
- Tags as coloured tiles (see "A tag's colour" below); the 12 most used, and a button "All N tags" (⌘3) when there are
  more. With 2 or more tags: a search box "Find a tag" that looks through **all** tags, not only the 12 shown.

### A tag's colour (the same everywhere: tiles, pills, the tag's page, the chips)
- A tag with a colour in Finder: that colour, a filled tag mark on its tile, a filled dot in its pill.
- A tag with no colour in Finder: a colour from the 32 group colours, picked by its name (FNV-1a of the lower-case
  name, modulo 32 — `Picks.stableIndex`), so the same name always has the same colour, on every Mac. A hollow tag mark
  on its tile, a ring instead of a dot in its pill. Never grey, never teal. Finder itself still shows it without colour.
- Recent files: the last 8. Click = Details. Right-click = the file menu.

### Folders
- All of iCloud Drive, one folder at a time: folders first, then files, by name. Hidden files are left out.
- A line of names (iCloud Drive › …) goes back up. Button Show in Finder.

### Tags
- Every tag found on a file in iCloud Drive, with the number of files, as coloured tiles. Button Read tags again (⌘R).
  Search box "Find a tag" (⌥⌘F; Esc empties it).
- Click a tag: every file that carries it.
- Tags are found through the Mac's own search index (Spotlight) when the app opens, plus every file the app knows.

### Groups
- Every group as a tile. Search box "Find a group" (⌥⌘F; Esc empties it). Click: its files, in the order added.
- Add files (file chooser) or drag files from Finder onto the tile or the page. Files outside iCloud Drive are refused
  with words.
- Edit group: name; colour (32: the 12 of 0.1 — violet, blue, pink, green, amber, red, indigo, coral, olive, brown,
  sky, magenta — and 20 more since 0.2: crimson, raspberry, rose, plum, purple, orchid, lavender, grape, navy, cobalt,
  cornflower, denim, emerald, forest, lime, moss, lemon, rust, mocha, sand; each has a day and a night shade; no teal,
  no grey); picture: every SF Symbol of the Mac (read from `/System/Library/CoreServices/CoreGlyphs.bundle/.../symbol_order.plist`;
  if that cannot be read, from `SFSymbols.txt` kept in the app, taken from macOS 26), less the symbols Apple restricts to its
  own products; the 30 suggested ones first; a search box (⌥⌘F) keeps names that have every typed word; a hover shows the
  name. Remove this group (⌘⌫, asks first; the files stay).
- Take out of group takes the selected files off the list only.

### Recent
- The last 60 files opened, tagged or noted in the app, newest first.

### Search
- Every word typed must be in the file's name, a tag, a group or the note.
- First what the app knows by heart, then names from the whole of iCloud Drive through the Mac's search index
  (at most 300).

### A list of files
- A row: a small real picture of the file (Quick Look thumbnail, 18 points; a folder or a file Quick Look cannot draw
  shows its icon; pictures are kept in memory by path, size and change date), name, up to 3 tags, note mark, link mark,
  cloud mark, up to 2 groups, the folder's name.
- Cloud mark (`icloud.and.arrow.down`, grey): the file is only in iCloud, not downloaded to this Mac. With room it says
  "In iCloud" too; its hover text: "Only in iCloud, not downloaded to this Mac. Opening it downloads it."
- Select one or more rows and the buttons appear, each with its key: Details (⌘I), Open (↩ / double-click), Show in
  Finder (⇧⌘R), Rename (⌘E, one file), Move (⇧⌘M), Take out of group (⌥⌘⌫, on a group page), Remove (⌘⌫). They wrap
  onto a second line when the window is narrow.
- Right-click: the same, plus Tags (click = on or off for all selected) and Groups (the same).
- Double-click a folder: goes inside.

### File work
- **Rename**: the box selects only the name, not the dot and the extension (`Invoice 4417.pdf` → `Invoice 4417`;
  `photo.tar.gz` → `photo.tar`; a folder, or a name without an extension: all of it — `Picks.renameSelection`).
  No `/` or `:`, not empty, no leading full stop, at most 240 letters. Never onto a name that exists.
- **Move**: choose a folder in iCloud Drive. Never overwrites; a folder cannot go into itself.
- **Remove**: asks first; the file goes to the Mac's Trash. Its record is marked removed and it leaves its groups.
- After a rename or move in the app, the record, everything inside a moved folder, and links that point there follow.
- After a rename or move **in Finder**, the app finds the file again through the Mac's pointer when it comes to the
  front. If it cannot, the row says "Not found".

## Details (sheet in the window, and the Finder panel)

- Top: the file's real picture (Quick Look thumbnail, 48 points), its name and folder. Several files: a stack mark.
- Tags: pills with a small cross (take off); **+ Tag (⌘T)** opens a small list: known tags and Finder's seven colour
  tags, a box to find by typing (every word), click puts a tag on or takes it off (a tick = on), ↩ takes the exact or
  first match, or makes a new tag with the typed name ("New tag "…"" row); Esc closes the list.
  A new tag has no colour in Finder until given one there (the app shows it in its picked colour, with a ring). Tags are written the Mac's own way and the colours are then put
  back (the Mac's own way forgets them): a tag keeps the colour it had on the file, a tag new to the file gets the
  colour the app has seen for that name.
- Groups: pills with a cross; **+ Group (⌘G)** opens the same kind of list for groups (with each group's picture);
  ↩ with a new name makes a group (it goes again on Cancel).
- **Last used** (under Tags, Groups and Links): the latest 5 tags, groups and links put on a file in Details or the
  panel (on Save), newest first, without doubles (`Picks.pushed`), as chips with their key in grey: tags ⌥⌘1–5,
  groups ⌃⌘1–5, links ⌃⌥⌘1–5. Click or key: puts it on this file, or takes it off when it is on (shown with a tick
  and filled). A removed group is not shown. A link to the file itself is not shown. Kept on this Mac.
- Links (one file only): **+ Link (⌘L)** opens a framed box right where the button was: "Address" (cursor there) and
  "Name" (optional), each labelled on its left; "Or" A file… / A folder… (must be in iCloud Drive); Cancel and Add (↩).
  After Add (or choosing a file or folder) the box closes, the new link is the first line just below, lit up in
  magenta for 2 seconds. Links are listed newest first. Each line: Open (full green) and Remove. `example.com` becomes `https://example.com`; any `name://…` address is an app link
  (`amspara://` is shown as "PARAGON link"). Open and Remove per link; a linked file that is gone says "Not found".
- Note (one file only): plain text; Enter makes a new line.
- Cancel (Esc) changes nothing. Save (⌘↩) writes tags to the files and the rest to library.json.
- Several files: shows the tags and groups all of them share; what is added goes on all, what is taken off comes off all.

## Finder's right-click item "File Mate…"

- A Service (`NSServices` in Info.plist, made from project.yml): menu name "File Mate…  ⌃⌥G" (a Service cannot show a ⌃⌥
  key itself, so the key is in the name as a reminder), for any file or folder (`public.item`), on by default
  (`NSRequiredContext`). Finder shows it at the bottom of the right-click menu, or under Services / Quick Actions when
  there are many.
- It opens the same panel as the Finder key for the files clicked on (same rules: outside iCloud Drive left out, in words).
  It also starts the app when it is not open. It needs the app installed in ~/Applications (the Mac reads Services from
  installed apps; `NSUpdateDynamicServices` is called at each start).

## The Finder key

- ⌃⌥G from any app (while AMS File Mate is open; its window may be closed): asks Finder for its selection and opens
  the small floating panel near the mouse with Details for those files.
- The panel has no title bar: it draws its own frame — window colour, rounded 14-point corners, a 1.5-point border
  (black 45 % by day, white 55 % by night) and a deep shadow (black 50 % by day, 80 % by night, radius 20) — so it stands
  out from the windows behind it. Drag its background to move it. Esc (Cancel) closes it.
- Nothing selected, files outside iCloud Drive, or no permission to ask Finder: the panel says so in words
  (with a button to System Settings for the permission).
- Settings › General: switch for the key; a red line if another app holds ⌃⌥G.
- Check link (no key needed): `amsfilemate://panel`. Pages: `amsfilemate://page/<start|folders|tags|groups|recent|settings>`.

## Settings

- General: Finder key switch; Open when the Mac starts (off at first); tag count and Read tags again; where things are
  kept, with Show the file in Finder.
- How it works: five parts, each one picture (day and night, invented values) with numbered circles and one-sentence
  lines; click a picture to see it bigger; "Signs in this app" (tag dot and ring, hollow tag, group pill, note, link,
  cloud "In iCloud", Not found, cross, plus, tick on a chip, grey key letters, green Open, tile number, green and red
  lines, red words).
- Notes: Also in Finder's comment (on at first).
- Weekly tidy reminder: on/off (on at first), day (Sunday at first), time (18:00 at first).
- What's new: every version, newest first.
- How it works (0.3): seven parts — start page, Folders, Filter/pictures/months, Inbox, Tags, Groups, Details — and
  Signs adds pin, due mark and Overdue, dashed suggestion, tick boxes, Linked from arrow, archive box, Inbox number,
  filter, automatic tag wand, Undo.

## Colours (one colour, one meaning)

Start indigo · Folders blue · Tags orange (each tag has its own colour: its Finder colour, or one picked by its name) ·
Groups violet (each group has its own colour) · Recent green · Notes brown · Links magenta · Search sky · Settings graphite ·
guide amber · What's new pink · Filter plum · Views denim · Inbox cobalt · Automatic tags olive · Due grape ·
Pinned orchid · PARAGON lavender · Remove red · a link's Open button full green (his pick). Grey letters in a button = its key.
No teal.

## Known limits (0.3)

- Mac only. No iPhone app yet.
- A file that is in iCloud but not on this Mac: name, tags, notes and links work; it cannot be searched inside.
- Search is by name, tag, group and note; not by the words inside files.
- Tags are read when the app opens and when Read tags again is pressed; a tag given in Finder meanwhile shows after that
  (the file's own row is always up to date after the app comes to the front).
- A new tag's colour can only be set in Finder (until then the app shows a colour picked by its name).
- The right-click item needs the app installed in ~/Applications.
- Automatic tags look at most 3,000 files per folder, and only at files added to the folder after the rule was made
  (unless "also the files there now" was ticked).
- Mail Companion has no "Copy link" button for a mail yet; a mail link (`amsmailcompanion://m?id=…`) can be pasted by hand.
- Drag-to-sort in a group works only with no filter on and in the List view.
- A file moved in Finder on **another** Mac is found here only if this Mac's own pointer follows it; otherwise "Not found".
- The Finder key needs the app open; nothing restarts it if it is quit.

## Added in 0.3 (every detail)

**Filter bar** (every list of files): Kind (Any kind, PDF, Photo, Spreadsheet, Text, Other — by the file's ending;
a folder passes only "Any kind"), Date (Any date, This week, This month, This year — by the date it changed),
Tag (any, No tag, or a tag; with a tag chosen, a second tag menu appears and both must be on the file). The filter
resets when the page changes. An empty result says "No file here fits the filter. Show all (⌥⌘0) brings them back."

**Views**: List, Pictures (a grid of big thumbnails with name and tag dots; space for Quick Look; double-click opens),
Months (the list cut into sections per month of the changed date, newest first). The choice is kept (`viewMode`).

**Kept searches**: ⌘S on a search names it and keeps the words and the filter. Tiles on the start page; a click puts
both back. Right-click › Remove.

**Quick Look**: space on a list or grid, the Quick Look button, or right-click. Shows the selected files; space or Esc
closes. The Mac's own Quick Look panel.

**Pinned**: ⌘P or right-click pins a file (date kept as `pinned`). Pinned files are listed at the top of the start page,
newest pin first, with an orchid pin on their row. A removed or vanished file loses its pin.

**Due date**: ⇧⌘U in Details picks a date (date picker; Remove clears). The row shows a grape calendar mark with the
day; past days say "Overdue" in bold. Start page "Due soon": due within 14 days or past. A reminder at 09:00 on the day
(notification `due-<record id>`; asks for permission the first time); clicking it opens the file's details. Reminders
are planned again when the app starts, comes to the front, and after every save.

**Inbox** (⌘6): files directly in `~/Downloads` (demo: its own Downloads) added in the last 30 days, newest first,
except those kept. Put away (⇧⌘M) asks for a folder of iCloud Drive (a folder outside is refused), moves the files
(a file whose name already exists in that folder is not moved, and the line says so), records Undo, remembers the folder, then opens Details of the first moved file. "Put
away in a recent folder" lists the last folders. Keep in Downloads (⌥⌘K) hides them from the Inbox. The side list shows
the count. Weekly tidy reminder (`tidy`): one notification at the chosen day and hour with the count, planned again each
time the app comes to the front and every hour; nothing when the Inbox is empty.

**Tags**: Suggested in Details = known tags whose name is a whole word of the file's path (a tag of several words: the
whole tag in the path), then the tags most used on other files of the same folder; never one the file has; at most 5;
dashed border. Name and colour (⌥⌘E / tile right-click): a new name renames it on every file that carries it (also
in kept searches, rules and last used); a name that already exists merges the two; the colour is written as the Finder
colour. Automatic tags (⌥⌘T on a folder): folder + tag, optional "also the files there now" (looked at in the background,
at most 3,000, one Undo); run in the background when the app comes to the front and every hour; each rule looks only
at files added since its last look (`ruleChecked` in the app's defaults), so a tag taken off by hand stays off; the
bottom line says how many were tagged. Listed on the Tags page with Remove.

**Groups**: `parent` puts a group inside another (no loops; the editor offers only groups that are not inside this
one). Top-level groups on the start page; a tile says "+ N groups inside"; a group page shows its smaller groups and a
trail of names. Removing a group lifts its smaller groups one level up. Make a group (⌥⌘G) on a folder makes a group
named after the folder (" 2" when the name is taken) with the files directly in it (not those in its folders). Drag to sort (List view, no
filter; since 0.3.1 by the grip ≡ at the front of each row — a plain row drag only draws a selection box on the Mac —
dropped between rows with the list's own insertion line; the grip carries the app's own drag type
`com.schabbauer.amsfilemate.sort`, so files or text dragged from Finder or other apps are never taken for a sort): the order is kept in the group. Note with tick boxes shown above the files; a click on a box ticks it and
saves. Cover: any picture file of the group; the tile shows it instead of the symbol. Archive: hidden from the start
page and lists; Groups page › Show archived (⌥⌘A) lists them with "Bring back". Share and more: Combine PDFs (asks
where; one new PDF, pages in group order; refuses while some PDFs are only in iCloud and starts their download), Zip
(asks where, Desktop at first; copies to a temporary folder first, same names get " 2"; the files stay), Email (a new
mail in the Mac's mail app with the files attached and the note as text; you send it yourself), Archive.

**Notes**: tick-box lines start with ☐ or ☑. Tick box (⌘K) adds "☐ " on a new line. "1 of 3 done" under a list.
Dictate (⇧⌘D) starts the Mac's dictation in the note. Finder comment: on Save the note is written as the file's Finder
comment when the comment is empty or still the old note — a comment written by hand is never replaced. Off in Settings.

**Links**: Linked from lists the files whose links point to this file (Open each). Safari page (⌥⌘S) asks Safari for
the front tab's address and title (needs permission once). A mail: the box takes an `amsmailcompanion://` link from the
clipboard. PARAGON task (⇧⌘P) opens `amspara://capture?text=<file name> + File Mate link&target=inbox`; nothing in PARAGON
is changed by File Mate. Copy link (⇧⌘C) copies `amsfilemate://file?path=<path>`; opening it brings File Mate to the
front with that file's details. Keys per link row: Open ⇧⌘1–5, Remove ⇧⌥⌘1–5.

**File work**: Undo (⌘Z, and the Undo button on the bottom line for 8 seconds). Undo puts back only the last step,
and only until something else is saved: a change without its own Undo (a tick in a group note, a new tile) or a change
joined in from another Mac ends it, so Undo never wipes later work. Files go back in two rounds through a passing name
(swapped names work); a file that cannot go back keeps its notes, groups, pin and due date where it is. Undo works for rename, rename many, move, put away,
remove (brings the file back from the Trash), tags, groups, notes, sort, automatic tag on existing files, tag rename.
One step back. Rename: ⌘D puts today's date (YYYY-MM-DD) in front, ⇧⌘D the day the file was made. Rename many (2 or
more files): date in front (made / today), replace words, add in front, add at the end, number them (1, 2, 3 with the
name you give); the ending always stays; a preview lists every old → new name; names that clash are refused before
anything moves; a folder chosen together with a file inside it is refused; done in two steps through a passing name ("Name (renaming …)"), so A→B, B→A works. Move to: the last folders.
Download (⌃⌘D) starts the iCloud download.

**Dock**: dropping files on the Dock icon opens the panel for them (the app claims every file type at rank None, so it
never becomes the default app for anything).

**Shortcuts** (App Intents): Tag files (files + tag), Add files to group (files + group name; makes the group if new),
Files with tag (tag → files). Only files inside iCloud Drive; others give a plain error.

## Added in 0.3.1

**Group due date**: `due` on a group (format stays 2; tolerant reading; joined between Macs like the other group
fields). Set in the group editor (Due date, same picker as a file's). `dueGroups` = live, not archived, with a due
date, and either no tick boxes in the note or at least one open box; soonest first. Start page › Due soon lists them
(within 14 days or past) above the files: picture, name in the group's colour, "Group", "1 of 3 done", the due mark; a
click opens the group, right-click › Edit group…. The group page's line under the name starts "Due 19 Dec · 1 of 3
done." (or "Overdue (…)"). Reminder `due-group-<id>` at 09:00 on the day with the tick count; a click opens the group;
planned again when a box is ticked, after the editor saves, and when a group is archived, brought back or removed;
an archived group's reminder click does not open it.

**Rename many**: two new names only clash when they land in the same folder (`Renamer.clash` with the files'
folders).

## Tools

- `Tools/install.sh` builds from nothing, checks the version matches What's new, installs to `~/Applications`, opens it.
  `--build-only` stops after the build.
- `Tools/pictures.sh` runs the built app with `-pictures <folder>`: an invented iCloud Drive in a temporary folder
  (never the real one), every screen by day and night; `guide-*` go into the app.
- `-demo` (and `-night`) open the app on the invented folder.
- `Tools/make-icon.py` draws the app icon (flat blue, white hand-drawn folder with a tag; thin 1.2 line, 1.9 for the
  small sizes, since 0.2).
- The demo folder has real little files (JPG pictures, one-page PDFs, texts) so Quick Look draws real thumbnails; three
  files act as "only in iCloud" (`Demo.cloudOnly`) so the cloud mark shows; the demo's Last used chips are filled in.
- Tests since 0.3 also `MoreTests` (10): filters, kept searches, automatic tag rule, groups inside groups, archive,
  sorting a group, links both ways, tick boxes, rename-many plans, tag rename/merge, app links, format 2 round trip.
- Tests: `swift test --package-path Core` (rules, joining two Macs, storage, tags on a real temporary file; since 0.2
  `PicksTests`: latest 5, a tag's stable colour, what Rename selects, filtering by typing).
