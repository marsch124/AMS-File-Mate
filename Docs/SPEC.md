# AMS File Mate — specification

Version 0.4 (5), 16 December 2026. Mac only.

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
| 0.4, this Mac only: Desktop as Inbox (`inboxDesktop`), screenshots (`screenshotsOn`, `screenshotsSince`, `screenshotsSeen`), where Inbox files went (`inboxMemory`, last 300), look-alike tags set aside (`notSameTags`), files removed in the app (`removedLog`, last 100); the demo uses `demo…` keys | The app's own defaults | No |
| Inbox files you chose to keep in Downloads | The app's own defaults (`inboxKept`, last 500; the demo uses `demoInboxKept`) | No |
| Folders you moved to last (Move to, Put away in a recent folder) | The app's own defaults (with the last used chips) | No |
| A note's Finder comment (since 0.3) | On the file itself (Finder's Get Info comment) | Yes (iCloud) |
| Last used tags, groups and links (the chips in Details) | The app's own defaults (`recentTags`, `recentGroups`, `recentLinks`); the demo copy uses its own suite `com.schabbauer.AMSFileMate.demo`, emptied at each start | No |

The folder `AMS File Mate` in iCloud Drive is not shown in the app's lists, and nothing can be moved into it.

**Desktop and Documents.** When they are kept in iCloud, `iCloud Drive/Desktop` and `iCloud Drive/Documents` are links
to `~/Desktop` and `~/Documents`. The app treats them as folders of iCloud Drive: a file Finder gives as
`~/Documents/x.pdf` is `Documents/x.pdf` here, and tags and search look in both places. The two link folders can be
opened but never renamed, moved or removed in the app.

### library.json (format 3 since 0.4)

- `format`: 3. A 0.3 app re-encodes only the fields it knows, so it would drop the 0.4 parts: it reads a format-3 file
  as "newer" and never writes over it (red band). Put 0.4 on every Mac.
- New in 3: a record and a group have `repeats` (`never`, `month`, `year`) and `repeatFrom` (the date he picked); the library has `tagSets` (`id`, `name`,
  `tags`, `group`, `changed`, `removed`), `templates` (`id`, `name`, `text`, `changed`, `removed`) and `folderPins`
  (favourite folders: `id`, `path`, `changed`, `removed`). All three are joined between Macs like groups (newer
  `changed` wins). The two starter templates (Invoice, Contract) have fixed ids, so two Macs never make them twice;
  they are offered without being stored until changed or removed.

### library.json (format 2, 0.3)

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

Side list (⌘1–⌘8): Start, Folders, Tags, Groups, Recent, Inbox (with the number of new files), Calendar, Settings. Version line at the bottom of the side list.
Search field on top (⌘F; Esc clears; the Clear button shows "esc").

### Keys (every button shows its key in grey inside it)

| Where | Button | Key |
|---|---|---|
| Everywhere in the window | Side list pages | ⌘1–⌘8 |
| | Go to (jump box; not while a sheet is open, where ⌘K is the tick box) | ⌘K |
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
| | Open all its files / Copy all its files to… (0.4) | ⌥⌘O / ⌃⌥⌘C |
| Folders (0.4) | Add to favourites / Favourite (a folder's page) | ⇧⌘S |
| | Empty folders | ⇧⌘E |
| Recent (0.4) | Removed in the app | ⇧⌘T |
| Calendar (0.4) | Back / Today / Next | ⌘[ / ⌘T / ⌘] |
| Jump box (0.4) | Choose / Go / Close | ↑ ↓ / ↩ / Esc |
| Note template sheet (0.4) | Tick box / Save | ⌘K / ⌘↩ |
| Inbox | Put away / Keep in Downloads / Look again | ⇧⌘M / ⌥⌘K / ⌘R |
| Details / panel (one file) | Open link 1–5 / Remove link 1–5 (0.4; were ⇧⌘1–5 / ⇧⌥⌘1–5) | ⇧⌥⌘1–5 / ⌃⇧⌥⌘1–5 |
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
- Check link (no key needed): `amsfilemate://panel`. All links: see 0.8 at the end. Pages: `amsfilemate://page/<start|folders|tags|groups|recent|settings>`.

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

## Known limits (0.4)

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
- (0.4) Screenshots are only renamed when the Mac keeps them inside iCloud Drive (such as a Desktop in iCloud); only
  pictures, and only ones taken after the switch was turned on, while the app is open (checked every minute).
- (0.4) Tags no file uses: only the names the app keeps itself (automatic tags, kept searches, tag sets). Finder's own
  list of tags cannot be changed from the app.
- (0.4) Empty folders looks at most at 20,000 items; a folder holding only empty folders shows after those are removed.
- (0.4) The Inbox suggestion learns only from files put away in the app, on this Mac.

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
the count. Weekly tidy reminder (`tidy`): one repeating notification (since 0.4.3: `repeats: true`, so it comes every week even
when the app stays closed) at the chosen day and hour, planned again each time the app comes to the front and every
hour. Words: "When AMS File Mate last looked: N new files in Downloads and M recent files without a tag." — with
nothing waiting: "See what is new in your Inbox and which recent files have no tag yet."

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
front with that file's details. Keys per link row: Open ⇧⌘1–5, Remove ⇧⌥⌘1–5 (0.4: Open ⇧⌥⌘1–5, Remove ⌃⇧⌥⌘1–5).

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

## Added in 0.5 (every detail) — his 19 picks of 16 Dec 2026 (13 "group adds up invoice amounts" not picked)

**Data (Core `More05.swift`, tests `More05Tests.swift`).** library.json **format 4**: new arrays `groupTemplates`,
`nameRules`, `tagNests`, `putAwayRules`, `folderLooks`, `saves`; `remindDaysBefore` on files and groups; link kind
`person`. A 0.4 app reads format 4 as "newer" and saves nothing. All new arrays join between Macs record by record (newest
`changed` wins) and are part of Undo (`restore`). Renaming/joining a tag carries name rules and tag nests along; a moved
folder carries its look and put-away rules; a removed folder loses its look. Forgetting a tag removes its name rules.

**1 Group templates.** `GroupTemplate` (name, colour, symbol, note, dueMonth/dueDay, repeats, remindDaysBefore).
Starters (fixed ids, removable like note templates): Tax year (green, building.columns, 4 tick boxes, 2 May, yearly,
14 days early) and Trip (blue, airplane, 4 boxes, no date). `nextDue` = next time that day of year comes, today counts,
31st → month end. New group editor › "Start from a template" (`groupTemplateMenu`) fills the editor; a taken name gets
the year ("Tax year 2027"). Settings › Group templates (`groupTemplatesPart`), editor `groupTemplateSheet` (Cancel/Save
⌘↩, Remove). Group menus: "Make a template from this group" (boxes unticked, due day kept as month/day).

**2 Checklist bar.** `ChecklistBar05` (3 pt, group colour, bottom of every group tile; `checklistBar-<name>`), value
`Checklist.progress`; none without tick boxes; hover "N of M ticked". The tile's file count is fixed-size (was pushed out).

**3 Early reminder.** Choices 0/1/3/7/14/30 days (`EarlyReminder`). Picker `earlyReminder` only with a due date, in
Details › Due and the group editor. `Reminders.planDue05` plans 9:00 notifications: day id unchanged
(`due-<id>` / `due-group-<id>`), early id `<id>-early`, words "Due in 7 days: X" / "Due tomorrow: X". Only future moments.

**4 Join groups.** "Join into…" (arrow.triangle.merge) in tile right-click and Share and more → confirm sheet
`joinGroupsSheet` (Cancel/Join) → `Library.joinGroups`: files appended without doubles, note appended, due date (with
repeat and early reminder) taken only if the target has none, cover if none, child groups re-parented, source removed.
One Undo, history line, page goes to the joined group.

**5 Calendar app.** Settings switch `calendarSwitch` (per Mac `calendarOn05`, off at first). On: EventKit full access,
own calendar "AMS File Mate" (id in `calendarID05`), all-day events = `Library.calendarItems()` (due files + due groups not
done), title "Due: name", URL `amsfilemate://due/<key>` (key `file:<uuid>` / `group:<uuid>`), map key→event in
`calendarMap05`, also found by URL so a second Mac makes no doubles. Runs on a background queue after every save, at start
and hourly; skipped when unchanged. Only events in its own calendar are ever touched. Off: asks to remove the calendar.
Denied: words + Open System Settings (Privacy › Calendars). Demo never touches EventKit. Clicking an event opens the
file's Details or the group.

**6 Name rules.** `NameRule` (word, tag, since). Word anywhere in the name without the ending, any capitals and accents.
Tags page part "Tags by file name" (textformat.abc, olive = automatic) + Settings; sheet `nameRuleSheet` with "Also tag the
files that have it now" (background job `tagJob05`, one Undo). `runNameRules05` runs first in `runRules`: a background walk
of iCloud Drive (≤ 50,000 names, at most once per 10 min), only files added since the rule / the last check (per Mac
`nameRuleChecked`), writes tags on the main thread, history `.tagged`.

**7 Take a tag off a folder.** Folder right-click "Take a tag off everything inside…" → `untagFolderSheet`: tags found
inside with counts, pick one → `tagJob05` with `TagWork.removing` (one run at a time via `tagging`, tags re-read before each
write, one Undo, history `.untagged`).

**8 Tags inside tags.** `TagNest` (tag, parent); `parentTag`, `setParentTag` refuses cycles ("A tag cannot go inside
itself, or inside a tag that is inside it."). Tags page `tagTree` with chevrons `tagFold-<tag>` (open state per Mac
`tags05Open`); a plain grid when nothing is nested or a filter is typed. Tag right-click "Put inside another tag…" /
"Take out of the tag it is inside"; tag editor "Inside" picker. Finder tags stay flat. Export shows "inside X".

**9 Copy/paste tags.** File right-click › Tags › Copy tags ⌥⌘C / Paste tags ⌥⌘V, and chips in Details. Copy = union of the
selected files' tags, kept in memory and put on the pasteboard as text. Paste = `TagWork.pasting` (adds only), one Undo,
history `.tagged`. In Details, paste goes into the shown tags; Save writes. Keys work while the menu or Details is open.

**10 Put-away rules.** `PutAwayRule` (word, folder). Longest matching word wins. On every Inbox read
(`applyPutAwayRules05`) new matching items are put away with the normal put-away (never overwrite; a clash stays), only
files that arrived after max(rule changed, first seen on this Mac `putAwayRuleSeen`); one notice with Undo, history
`.putAway`. Missing folder: red "folder not found", files stay. Inbox heading "Put-away rules (n)" → `putAwayRulesSheet`,
editor `putAwayRuleSheet`; same list in Settings; Inbox row right-click "Make a rule from this file…". Off in demo.

**11 Any folder as an Inbox.** Settings "Also an Inbox" (per Mac `inboxExtraFolders`), Add folder (NSOpenPanel) / Remove;
refuses folders inside iCloud Drive, the home folder, Downloads, Desktop, doubles. Items carry the folder's name as place.

**12 Name this paper.** Inbox row right-click (one file) → `namePaperSheet`: date (default made date), from whom (earlier
words per Mac `scanFromWords`), what; live preview `ScanName.make` ("yyyy-MM-dd From What.ext", / and : become -);
Cancel/Save renames in place (`renameInboxFile05`, works outside iCloud Drive too) with Undo and history; row stays.

**14 People.** Details › Links › "+ Person" (`addPerson`): asks Contacts access, searchable list (`personSearch`), stores
`FileLink(kind: .person, target: card id, title: name)`; Open shows the card (`addressbook://id`). Start › People chips
(`peopleStart`), page `.people` (`peoplePage`) and `.person(id)` (`personPage`, Open in Contacts). Go to (⌘K) lists People.

**15 Export.** Settings "Save everything as a readable page…" (`exportEverything`): save dialog, default
"AMS File Mate everything yyyy-MM-dd.html", `Export.html` (groups with facts/note/files, tags with files, notes and
links), all text escaped; shown in Finder afterwards.

**16 Follow Finder.** Bar on top of the Finder panel (`followFinder`, scope symbol, purple; per Mac). While on, the panel
stays open, Finder's selection is read about once a second only while Finder is in front and the panel shows files; new
files load. Unsaved changes: "Finder has other files selected. Save or Cancel first." (`followFinderWait`); Save keeps the
panel open and loads the new selection. Plain Cancel closes. Text typed in a half-filled New link form does not count.

**17 History.** `HistoryLog` in Application Support/AMS File Mate/history.json (this Mac only), 90 days, at most 3,000
steps, steps with no file dropped. Logged: rename, move, remove, Details save (tags on/off, groups, note/links), group
membership, tag sets, tag/untag everything inside, name rules, paste, put away (by hand and by rule), join groups.
Page ⌘9 (`historyPage`, raspberry): day headings Today / Yesterday / weekday date; time, kind symbol, words, up to 3 file
names (click = Details, grey = gone) + "and N more"; empty words (`historyEmpty`).

**18 Widgets.** Extension `com.schabbauer.AMSFileMate.Widgets` (sandboxed, app group `D24ENP83QQ.amsfilemate`). The app
writes `~/Library/Group Containers/D24ENP83QQ.amsfilemate/widgets.json` (due items for 3 weeks, ≤ 12; Inbox count) only
when changed, never in demo, then reloads widgets. Due soon (small 3 rows, medium 4 + kind symbol, "+N more", "Overdue"
bold, Today/Tomorrow/date; empty "Nothing due in the next two weeks"; tap → Start). Inbox (small; count; "Nothing new to
put away"; tap → Inbox). Timelines refresh each midnight for 7 days. Before the first write: "Open AMS File Mate once".

**19 Folder look.** Folder right-click "Colour and symbol…" → `folderLookSheet` (32 colours, SymbolPicker, Cancel/Save,
Plain folder). Shown in folder rows, grid and favourite-folder chips.

**20 Other Macs.** Before each save `stampThisMac05`: per-Mac UUID (UserDefaults) + computer name
(SCDynamicStoreCopyComputerName) → `Library.saves`. Settings "Your other Macs" (`otherMacs`): "<name> last saved today at
14:20" / yesterday / date, or "No other Mac has saved yet." (`otherMacsNone`).

**After the two review rounds.** Put-away rules: never on a Desktop that lives in iCloud Drive; skip .part/.crdownload/
.download/.tmp, empty files, files changed in the last 30 s and files with a .part/.crdownload twin; a name a rule moved in the
last 7 days is not moved again (Undo sticks; next month's same name goes); a paper just named stays until the next start.
Automatic runs (put-away rules, name rules) keep an Undo step only when the user has none (they never take its place).
Name rules: at most 300 files a run, written in the background (tags read again just before), marks move on when all hits
are written. Join never into a group inside the source (refused in Core, hidden in the menu); tag loops show at the top.
Calendar: before making the calendar, sources are refreshed; with two "AMS File Mate" calendars the one with most own items
stays, a duplicate with strictly fewer loses its own items, on a tie nothing is removed, a calendar is never removed
automatically; no sync while the library is unreadable or the other Mac's save is not merged yet. Reminders: all due
notifications (files, groups, early, day) in one list by time, the soonest 60 planned. History: ≤ 200 paths per line (the
words give the full count), written in the background at most once a second, flushed on quit. Follow Finder: the early
reminder counts as an unsaved change; Finder is asked on the main thread (NSAppleScript), at most 500 files. Contacts:
an unknown card id falls back to the exact stored name only.

**Screen checks.** `view.screenID(id)` + `Pictures.expect(id, in:)` in the picture run print SCREEN OK / MISSING for
every new screen (20 checks).

## Added in 0.4.3

- Weekly tidy reminder repeats by itself (see Inbox); its words name the counts as "when AMS File Mate last looked".
- Tag everything inside: tag writes off the main thread, progress in the window line, one run at a time, one Undo step (see Tags).
- Known: ⌘Z after a very big run still puts the tags back on the main thread (a short pause); an Undo-able action done
  while the run goes is replaced by the run's own Undo step (only the last action can be undone).
- No Core rule changed, so no new test.

## Added in 0.4.2

**Finder right-click "File Mate: tag set or group…"** (the 0.4.1 Service renamed; `NSMessage` stays `tagSetFileMate`).
The menu (`TagSetMenu`): grey line with the file's name or "N files"; grey line for files outside iCloud Drive; grey
heading "Put a tag set on" with the sets (as 0.4.1); grey heading "Put in a group" with every active group (not archived),
by name, its SF Symbol in its colour; a tick (menu state on) when every clicked file is already in it — a click then
takes them out, otherwise puts them in (`setMember`, one Undo step, window line + Mac notification "Put in a group" /
"Taken out of a group"); "New group…" brings the app to the front (opens the main window again through `WindowOpener`
when it was closed) with the group editor, the files in `addPaths`; Cancel.

## Added in 0.4.1

**Calendar Done tick**: each Calendar item on its real due day (not the paler later returns of a repeating one) has a
small `checkmark.circle` (due colour) at its trailing end; a click calls `markDone(path:)` / `markDone(group:)` — the
same as the Done button (repeating: next date counted from `repeatFrom`; single: the date goes; one Undo step;
reminders planned again). The page's subtitle says "click its tick to mark it done"; hover: "Done: …".

**Finder right-click "File Mate: tag set…"**: a second Service (`NSMessage: tagSetFileMate`, same port, `public.item`,
on by default). It pops an `NSMenu` at the mouse (`TagSetMenu`): a grey first line "Put a tag set on <name>" /
"… on N files"; a grey line when some files are outside iCloud Drive (they are left as they are; the Mac's own top
folders count as outside); every live tag set by name with its tags and group in small grey letters (hover: the same);
Cancel. No tag sets: "No tag sets yet. Make one in AMS File Mate › Tags." A click runs `apply(set:to:)` (one Undo step,
tags added, group joined), shows the line in the window and a Mac notification "Tag set put on — <set> is on N files.".
Like the other item, it starts the app when it is not open.

## Added in 0.4 (every detail)

His 19 picks of 16 Dec 2026 (the 20th, older versions of a file, was not picked).

**Due mark on group tiles**: a group with a due date shows, on its tile (Start, Groups page, groups inside a group),
`calendar.badge.clock` (or `repeat` when it repeats) and the day ("19 Dec", or "Overdue"), in the due colour (grape).

**Small pictures on group tiles**: the first three files of the group as 14-point Quick Look pictures, under the name.

**Repeating due dates** (`Repeat`: Once / Every month / Every year): a picker beside the due date in Details and in Edit
group (only shown when there is a date). `Repeat.next(after:from:today:)` steps one month or year, counted from the date
he picked (`repeatFrom`, set with the due date; kept by Done) each time (31 Jan → 28 Feb → 31 Mar, also over several
Done clicks; 29 Feb in a leap year → 28 Feb, back to 29 Feb in the next leap year), and keeps stepping until the date is today or later. **Done** (a small
outlined button with `checkmark.circle`): on Due soon rows (files and groups), on a group's page, in Details, and in a
file's right-click menu. A repeating file/group moves to the next date; a single one loses its date (and its repeat).
A repeating group also moves on by itself when the last open tick box of its note is ticked (`rollIfAllTicked`); then
every box is open again (`Checklist.unticked`). Done and the roll have an Undo step. The reminder title says
"(every month)" for a repeating file. The repeat mark (`repeat`, grape) shows after the due mark in file rows and Due soon.

**Calendar** (side list ⌘7, colour crimson; Settings moved to ⌘8): a month grid (weeks start on the Mac's first
weekday), today marked with a filled number. Each due file (`doc`, grape) and group (its own picture and colour) on its
day, at most three per day then "+ N more"; a repeating one also on every day it comes back in that month (paler,
with the repeat mark; `Repeat.days(from:in:)`, end of the month not counted). Click: a file opens its Details, a group
its page. Back ⌘[, Today ⌘T, Next ⌘].

**Make a group of a folder, also the folders inside**: Make a group (⌥⌘G) on a folder that has folders inside asks
(Only the files in this folder / Also the files in the folders inside it / Cancel). Right-click a folder › Make a group
of everything inside does the second at once. Deep: hidden files and the app's own folder left out, a package (app)
counts as one file, at most 3,000 (the line says so), sorted by path.

**Tag everything inside** (right-click a folder): sheet with a tag box and Pick a tag; "Tag them" (↩) / Cancel (Esc).
Every file in the folder and its folders (at most 3,000, hidden files and the app's own folder left out) gets the
tag, in the background; one Undo step; the tag goes to Last used. Since 0.4.3 the tag writes (`FileTags.write`, with the
colours as they were at the start) also run in the background; the window line says "Tagging the files
in X… n of N" (said again about every second, also while looking: "Looking for the files in X… n so far", because
the line clears after 3 s); each file's tags are read again right before its write (a tag added meanwhile stays and
is what Undo puts back); one run at a time (`tagging`; a second start says "Still tagging…"); none to change → "Nothing
to tag: every file in X has the tag T already"; at the end `tagCache`, `tagIndex` and `tagColours` are brought up to date on the main thread from the
tags read back, the Undo step holds each file's tags from before, and the line says how many have the tag and how many
could not be changed.

**Tag sets** (`TagSet`, colour coral, mark `tag.circle`): Tags page › Tag sets › New set; sheet with name, tags (type or
Pick; pills with a cross), an optional group, Remove this set, Cancel/Save. In Details and the Finder panel a "Tag sets"
row of chips (name and a small count of tags + group); a click puts the set's tags and group in the draft (saved with
Save); a chip shows a tick when all of it is on already. A renamed or joined tag follows in sets.

**Tags that look the same** (`TagWork.lookAlike`): same but for capitals; one is the other plus s, es, n or en (both 3
letters or more); or one letter apart when both have 5 letters or more. Grouped (`lookAlikes`), most used first. A band
on top of the Tags page (colour rust, `equal.circle.fill`): pills with counts, "Join into <first>" (every file of the
others gets the first; one Undo; colour of the first kept) and "Not the same" (remembered on this Mac).

**Tags no file uses**: the names in automatic tags, kept searches and tag sets that no file carries. A part at the end
of the Tags page: pills with a cross (one) and "Remove all N" / "Remove it". Removing drops the rule, takes the tag out
of searches' filters and out of sets (`forgetTag`), one Undo. Finder's own tag list is not touched (said on screen).

**Desktop as a second Inbox**: Settings › Inbox switch (off at first; the demo always shows it). Desktop files of the
last 30 days join the Inbox, each row marked "Desktop"/"Downloads" when the switch is on. "Keep in Downloads" reads
"Keep where it is" then.

**Inbox suggestion** (`InboxMemory`, this Mac, last 300): putting a file away remembers its name words (letters only,
3+ letters, no ending) and kind with the folder. A new Inbox file that shares at least one word with an earlier one
gets a dashed "Put in <folder>" button (2 points a shared word, 1 for the same kind, newest wins a tie, only a folder
that still exists). One click puts it away there (then Details opens as with Put away).

**Screenshots**: Settings › Screenshots switch (off at first; turning it on notes the time). Every minute while the app
is open (and when it comes to the front), the Mac's screenshot folder (`com.apple.screencapture` `location`, else
~/Desktop) is looked at — only when it is inside iCloud Drive (Settings says so in red otherwise). A picture added since
the switch, named like a Mac screenshot ("Screenshot…", "Screen Shot…", "Bildschirmfoto…") or carrying the Mac's
screen-capture mark while it still has the Mac's date-and-time name (another language), is renamed
"yyyy-MM-dd Screenshot HH.mm.ss.png" (" 2" etc. if taken; never overwrites) and gets the tag Screenshot. Each one only
once (`screenshotsSeen`, the moment it was made, last 500, this Mac): a name he gives it afterwards is kept.

**Empty folders** (⇧⌘E on the Folders page, colour sand): a sheet that looks through the folder shown (iCloud Drive at
the top) for folders holding nothing but .DS_Store (a custom folder icon, a hidden file or an iCloud placeholder counts as something); the top links (Desktop, Documents), packages, hidden folders
and the app's own folder are never offered; at most 20,000 items. Tick boxes, Tick all, "Remove N" asks first, then
Remove (Trash, Undo); each folder is looked at again just before, and one that is no longer empty stays.

**Go to** (⌘K, or "Go to ⌘K" beside the search; colour cornflower): a sheet with a box; pages, groups (archived marked),
tags, and folders (favourites, recent move folders, folders of known files). Every typed word must be in the name or
kind; at most 30; ↑ ↓ choose, ↩ goes, Esc closes. ⌘K works only in the window itself (inside a sheet it is the tick box).

**Open all its files** (⌥⌘O; Share and more on a group's page, the Group menu, right-click a group tile): opens every
file (not folders); with more than 10 it asks first.

**Favourite folders** (`FolderPin`, colour lemon, `star.fill`): right-click a folder › Add to / Remove from favourite
folders, or on a folder's page "Add to favourites" / "Favourite" (⇧⌘S). A row of chips under the folder line on every
Folders page; the open one is filled; right-click a chip removes it. They follow a rename or move in the app and go
when the folder is removed. (The group editor's Picture field now has `photo.fill`, so the star means only this.)

**Removed in the app** (⇧⌘T on the Recent page, colour emerald): every file removed in the app is noted with its place
in the Trash (`RemovedLog`). The sheet lists them newest first; "Put back" moves one from the Trash to its old place
(making its folder again if needed; refused when something has that name there). Gone from the Trash: "No longer in
the Trash" and Forget. A file that went back by Undo is forgotten.

**Note templates** (`NoteTemplate`, colour mocha): Details › Note › Template menu adds the text at the end of the note.
Starters: Invoice ("Amount: / Paid on: / Paid by: ") and Contract ("Ends on: / Notice period: / ☐ Cancelled").
Settings › General › Note templates: chips (click to change) and New template; sheet with name, text, Tick box (⌘K),
Remove this template, Cancel / Save (⌘↩).

**Copy all its files to…** (⌃⌥⌘C; Share and more, Group menu): choose any folder (a USB stick too). In the background,
each file read through the Mac's file coordinator (an iCloud-only file is fetched first) and copied; a name that is
there gets " 2", " 3"…; a line at the bottom "Copying 3 of 12…"; at the end Finder shows the folder, or the line lists
what could not be copied.

**Tests** (More04Tests, 5): repeating next date and roll with unticking; look-alike tags; Inbox suggestion; screenshot
names; tag sets / templates / favourites joined between Macs, renamed tags in sets, unused tags, format 3 round trip.
38 Core tests in all.


## Added in 0.6 (every detail)

**Web links** (`WebLink`, colour forest, mark `link.circle.fill`; Core `More06.swift`, app `Links06.swift`): a page on
the web kept in groups and under tags, next to the files. It is not a file in iCloud Drive: everything about it
(id, url, title, note, tags, group ids, added, changed, removed) is in `library.json` under `webLinks`.

**Format 5**: `Library.currentFormat = 5`. A 0.5 app would drop `webLinks` when it saves, so it reads a format-5 file as
"newer" and saves nothing (the existing rule). A format-4 file loads as it is (no links) and is written as 5 at the
next save. On load, a link whose address is not a web address is left out (a link is opened from here).

**What counts as a web link** (`WebLinks.url(from:)`): one piece of text without spaces or line breaks, at most 2,000
characters, http or https, with a real site name (a dot and an ending of two letters or more, or localhost, or a
number address), no user name or password in it. `<https://…>` is unwrapped. Without `https://` in front only
`www.…` or a site with a page behind it (`site.com/page`) counts, and gets https. Everything else (plain words, a file
name, mailto:, file:, javascript:, an app's own link, two links) is not a web link.

**Getting it in**: ⌘V in the main window (Edit › Paste), Edit › Paste Link, and + Add link (⌘V) on the start page under
Web links. The Edit menu's Cut/Copy/Paste/Delete/Select All are the app's own items now (`PasteCommands06`); they send
the usual actions. ⌘V rule (`EditKeys.paste`): in a sheet, in the Finder panel, or with something other than a web
link copied while a text box has the cursor → the usual paste into the text box. In the main window itself with a web
link copied → the link sheet, also while the cursor is in the search box. Nothing copied / not a web link and no text
box → a red line at the bottom ("What you copied is not a web link, so nothing was added…"; the copied text itself is
never shown). A sheet already open → "Close the open sheet first". The library cannot be saved (newer format,
unreadable) → a red line, no sheet. Paste tags (⌥⌘V) is untouched. + Add link with nothing usable copied opens the
sheet empty, cursor in Address.

**The sheet** (`webLinkSheet`, 480 wide): Title; Address (+ Get title); Groups (pills with a cross, Pick a group — the
groups in use); Tags (pills, a box for a new tag with ↩, Pick a tag — every known tag; names are matched to known tags
capitals aside; tag-name rules as for files); Note (Enter = new line); for a saved link Open in the browser and Remove
this link (asks first); Cancel (esc) / Save (⌘↩, full colour). A new link starts with the group or tag whose page is
open. A pasted address that is saved already (`WebLinks.key`: capitals of the site, www., http/https, a slash at the
end and the part after # aside) opens that link, and the sheet says so; Save with an address another link has is
refused with words. An empty title becomes the site's name. Save that cannot be written keeps the sheet open.

**Title from the page** (`WebTitle06.fetch`): for a newly pasted link, in the background: one request, no cookies, no
cache, at most 8 s and 256 KB, only an HTML answer with status 2xx; the first `<title>` is tidied
(`WebLinks.title(fromHTML:)`; titles like "Just a moment…", "Sign in", "Access denied" count as none). Found → the
Title box (only while it still holds what the app put there). Not found (no internet, sign-in needed, http blocked by
the Mac) → the site's name, and a line says so. Never in the demo. Closing the sheet stops it.

**Where a link shows**: the start page part Web links (newest 5, Show all N); above the files on a group's page
(oldest first), a tag's page (by title) and the search page (every typed word in title, address, note, a tag or a
group name) — a pale forest block "N web links — double-click one, or Open…". With the file filter on, the block says
the links are not shown. A row: mark, title, up to 3 tags, note mark, up to 2 groups, the site, Open, Details;
double-click opens it in the default browser (only http/https is ever opened); right-click: Open in the browser,
Details…, Copy the address, Take out of <group>, Remove. Group and tag tiles count links too; headings say
"3 items and 1 web link". `allTags` includes tags only links carry.

**Following along**: renaming/joining a tag renames it on links (`webLinkTagRenamed`, inside `tagRenamed`); joining
groups moves links (`webLinksJoined`); a removed group's id is dropped from a link at its next save and never shown.
Undo (⌘Z) covers add, change and remove (`restore` knows `webLinks`). Two Macs: links join by id, the later `changed`
wins the whole link; a removed link stays as a mark. The readable page (Settings) has a part Web links. Tags no file
uses: a tag a link carries counts as used.

**Not in 0.6**: web links are not in History, the Calendar, the widgets, the Finder panel, Shortcuts or the ⌘K box;
they have no due date and cannot be pinned or sorted by hand in a group. How it works › Web links has words only (no
picture yet).

**Tests**: `More06Tests.testWebLinkRules` (what is a web link, same-address key, title from HTML, save/find, tags and
groups following, round trip as format 5, two Macs, a format-4 file, a non-web address in the file). Screen test in
the picture run (`shots06`): `webLinksBlock`, `pasteOpensSheet` (the ⌘V call with an invented copied link on a group's
page opens `webLinkSheet` with that group), `notALinkLine`. The picture run never touches the real clipboard
(`AppModel.clipboardText06`).

**After the review round (0.6)**: `AppModel.save()` says whether the file was written; a link save or removal that was
not written is taken back in the app too (the sheet stays open, the red line says why). The links block on a group,
tag or search page shows 4 rows, then "Show all N" in a box that scrolls (190 high). The "you already have this
address" check runs only for a new link or a changed address (two Macs may each have saved the same one; both stay
changeable). The page's title is looked up by itself only for an address without a question-mark part (it could be a
one-time link); Get title does it on request. `WebLinks.key` keeps a part after # that starts with / or ! (a page, not
a place on a page). The address is checked again after encoding (2,000 characters); a note keeps 4,000 characters.
Numbered HTML marks in titles (`&#228;`) are decoded. ⌘V with no window open opens the window, then the sheet. A
conflict copy of library.json written by a newer app is never joined and dropped (`Store.readDisk`).
Known, left: a tag only links carry has no lasting colour of its own (Name and colour changes nothing that stays);
a page not in UTF-8 can give a title with wrong letters; a 0.5 app still running on another Mac at the very moment
both save can drop the links from the file (put 0.6 on every Mac first).

## Added in 0.7 (every detail)

Version 0.7, build 11. library.json stays **format 5** (nothing new is kept in it); a Mac on 0.6 keeps working.

**Web links in Go to (⌘K)** (`WebLinks.found`, Core `More07.swift`; `JumpBox.linkHits`, `Views04.swift`): with something
typed, the saved links whose title (the shown title: the site's name when there is none), address or note hold every
typed word (any capitals) are listed below the places — at most 12, links whose title fits first, then by title.
Removed links never; tags and group names are not looked at (those are found as tags and groups). Nothing typed: no
links. A link's row: `link.circle.fill` in forest, its title, "Web link · site · opens in the browser"; identifier
`jumpLink-<title>`. ↩ or a click calls `openWeb` (only http/https, as in 0.6) and closes the box; the page and the
search box of the window are left as they are (for a place they are cleared, as before). The box's words: "A group,
tag, folder, page or web link" and "↩ goes (a web link opens in your browser)".

**Safari Share menu** — a Share extension `AMSFileMateShare` (`com.schabbauer.AMSFileMate.Share`, App/Share,
embedded in Contents/PlugIns, sandboxed, app group `D24ENP83QQ.amsfilemate`, extension point
`com.apple.share-services`, shown for one web address or web page). Signed like the app (Apple Development, no
profile); no sign-in is needed. `Tools/install.sh` makes the installed one known (`pluginkit -a`), switches it on
(`pluginkit -e use`) and takes the build copy out again. If Safari does not show it: System Settings › General ›
Login Items & Extensions › Sharing › AMS File Mate (Settings › General › Safari Share menu says so and has a button
that opens System Settings).

*Why it does not write library.json itself*: the extension is sandboxed and cannot reach iCloud Drive, and one
writer per Mac keeps the save rules in one place. So the storage is the same library, reached through the shared
group folder:
- `~/Library/Group Containers/D24ENP83QQ.amsfilemate/Shared links/<id>.json` — one waiting file per shared link
  (`SharedLink`: format 1, id, url, title, note, tags, groups, shared). Written whole (atomic) and read back before
  the sheet closes; the sheet keeps one id, so Save pressed twice is one link.
- `…/share-choices.json` (`ShareChoices`) — written by the app after every save, after the tags were read, at the
  start and when it comes to the front, only when changed: the active groups (id, name, symbol, colour by day and
  night as RRGGBB), every tag name, and `canSave` (false while the store is read-only).
- After writing, the sheet posts the Mac-wide signal `com.schabbauer.AMSFileMate.shared-link`; the app listens
  (`Share07State.listen`) and takes the link in at once. Without the signal it is taken in when the app comes to
  the front or starts.

*The sheet* (`ShareSheet`, 420 × 500): mark + "Keep in AMS File Mate" in forest; the address (one line, middle cut);
Title (from Safari: the item's title, else its text, else the suggested name, else the site's name; 200 characters
at most); Groups and Tags as chips in a wrapping row that scrolls (pale + symbol = not chosen; full colour + white
tick = chosen); "New tags, with commas between"; Note (Enter = new line; more than 4,000 characters is refused with
the count); one line of help; Cancel (esc) and Save (⌘↩, forest, off until the address is read) side by side, equal
width. No choices file yet: "Open AMS File Mate once: then your groups and tags show here." `canSave` false: a red
line says the link will wait. No web address from the page: a red line, Save stays off. A failed write: a red line
with the Mac's reason, the sheet stays open, nothing is added. Identifiers: shareSheet, shareTitle, shareGroup-<name>,
shareTag-<name>, shareNewTags, shareNote, shareProblem, shareWaits, shareCancel, shareSave.

*Taking in* (`AppModel.takeInShared07`, `Library.takeIn`): never in the demo. For each waiting link, oldest first:
- its id is already in the library (also as a removed link) → nothing changes, the file goes (the app closed after
  saving but before letting the file go; a link he removed does not come back);
- its address is saved already (`WebLinks.key`) → joined: tags and groups added, a note added under the note (not
  when the same words are already there), the title kept unless it was empty or only the site's name;
- else a new link with the waiting file's id, `added` = the time it was shared;
- an address that is not a web link → not taken, the file stays and counts as unreadable.
Before that, what another Mac saved meanwhile is joined in (so its address is joined, not saved twice). The library
is then saved once; an older Undo step ends there (it would take the new links away again). The store refuses a
newer format. Only after a written save do the waiting files go. Not written, or the
store read-only (newer format, file not readable): the library in the app is put back, every waiting file stays, and
a red line says "N links from the Share menu wait…" — once per count, not at every coming to the front. Unreadable
files (damaged, or format above 1) are never removed; a red line counts them once and Settings shows the waiting
folder. Lines said: "Web link added from the Share menu: <title>", "N web links added…", "<title> was saved before:
its groups, tags and note were added to it".

**Settings › General › Safari Share menu** (`ShareSettings07`): the two explaining lines, Open System Settings, and
"N shared links wait" + Show the waiting folder when any wait.

**Words**: What's new 0.7; How it works › Web links (+4 lines) and Go to (+1 line), words only — no pictures this
release (his word, 18 Dec 2026); Signs: the web link mark also says ↩ in Go to opens it, and the chosen chip of the
Share sheet (full colour + tick).

**Tests**: `More07Tests.testGoToAndSharedLinkRules` (the Go to rule; the waiting folder: order, damaged and newer
files; added / joined / already / not a link; a file only goes when asked; a newer library is not written; the
choices file; typed tags).

**Not in 0.7**: the Share sheet does not read the title from the internet (it uses what Safari hands over); it shows
in other apps' Share menus only when they share a web address; no History entry for shared links; iPhone.

**After the review round (0.7)**: taking in waits while a web link's sheet is open in the app (tried again every 15
s) and while iCloud Drive is not there on this Mac (a red line says so); Undo ends when links are taken in; a shared
note that would make the saved note longer than 4,000 characters is not added and a red line says so
(`joinedWithoutNote`); the sheet refuses a title over 200 characters with the count, says "too long" for an address
over 2,000 characters, and gives up with words after 6 s without an answer from Safari; chips start at the left and
the row names sit at the top.
A waiting file whose note did not fit is not removed but put aside in `Shared links/Notes not added/` (Settings shows
a button to it), so the note's words are never lost.

## Added in 0.7.1 (reminders made safe)

Version 0.7.1, build 12. library.json stays format 5.
- `Reminders.hand`: reading, removing and adding waiting reminders runs on one serial background queue, never on the main thread. Reminders no longer wanted are removed; wanted ones are added under the same id, which replaces. A late answer to the permission question never brings back an older plan (`turn`). The list of waiting reminders is waited for at most 10 seconds; without it nothing is removed, the wanted ones are still added.
- `planAll` does nothing while `LibraryStore.readOnly`, `AppModel.startedEmpty` (the file could not be read and no good one has been read since the start) or `AppModel.rootMissing` is true: the waiting reminders stay as they are, and changes to due dates or to the weekly reminder count from the next good load.
- Permission is asked for at every plan (the Mac shows its question only once), so an "Allow" given later in System Settings counts at the next plan. Not allowed, or a reminder the Mac did not take: `AppModel.reminderProblem`, a red line in Settings › General › Weekly tidy reminder (`reminderProblem`). "Could not be set" goes when a later plan succeeds.
- A click on a reminder (`AppModel.openFromReminder`): brings the window back when it is closed, minimised or hidden (the rest follows 0.5 seconds later); a file or group that is gone gives a red line; with a sheet open the page, the group and the file's details all wait until that sheet is closed (`ReminderWait`).

## 0.7.2 (13), 31 December 2026 — boxes to type in

Every text box stands in one clear box, the same by day and night: `SeenBox` (`App/Sources/SeenBox.swift`, also built into the Share extension). Typed fields use `.textFieldStyle(.seen)` (before: Apple's rounded frame). The main search got a framed capsule like the small search box; the note of a web link (window and Share sheet) uses the same box. Boxes that already had their own fill and frame are unchanged.

## 0.8 (14), 1 January 2027 — a group in a PARAGON project, links that always show the window

Version 0.8, build 14. library.json stays format 5. Code: `Core/…/More08.swift`, `App/Sources/Links08.swift`.

**Add to PARAGON project…** (`groupToParagon`, mark `paperplane`): a group tile's right-click menu (start page, Groups
page, groups inside a group), the group page's Share and more, and the Group menu. No key. It opens
`amspara-pick://capture?text=[<name>](<link>)&pick=project&note=1`; `+` is written %2B. Title: one line, spaces collapsed,
`[ ]` → `( )`, at most 200 letters, "Group" when empty. Lines said: "Handed to PARAGON. Choose the project there. To take
it out again later, do that in PARAGON." (only after the Mac says the link was opened) · only `amspara` opens → to
its Inbox, "Update PARAGON to choose a project. Sent to its Inbox." · neither → "PARAGON is not on this Mac." · not opened →
"PARAGON did not open, so nothing was handed over. Try again." A second click while one is on its way does nothing.
After 10 seconds without an answer from the Mac it can be
tried again. File Mate keeps nothing about it; taking it out happens in PARAGON. A group that was renamed and is added again to the
same project gives a second line there, because the address holds the name.

**Group link** `amsfilemate://group/<id>?name=<name>`: everything but letters, digits and `-._~` is percent-encoded in the
name. `Library.findGroup`: 1. by id (inner and archived groups too); 2. the group it was joined into, through several joins,
with the line "A was joined into B."; 3. by name, without capitals and accents, only when exactly one group has it;
several → a red line says so; 4. "The group "<name>" is not in this Mac's list. It was
joined, removed, or has not arrived from iCloud yet." Names from a link are cleaned
and shown with at most 60 letters. Opening a link writes nothing of its own.

**Joined groups**: the removed group stays as a mark (as before); its `cover` now holds the id of the group it went into.
`cover` has been in the format since 0.3, nothing reads it on a removed group, and 0.7 keeps it when it saves. (A new
field would not work: 0.7 reads only the fields it knows and drops the others when it saves.) Joins made
by 0.7 or earlier leave no such id: their old links go on to steps 3 and 4.

**All links** (`file`, `group`, `due`, `page`) go through `bringWindow08`: unhide, bring forward, un-minimise or open the
window, asked again once a second up to 10 seconds while the app starts. With a sheet open they wait until it is closed
(`whenNoSheet08`); a file whose details are open already stays as it is. All but `page` wait for the library (`whenLibraryIsHere08`, every 3 seconds, with
a line that says so): a file while library.json cannot be read yet or iCloud Drive is missing, up to a minute (a Mac without
any library opens it at once); `group` and `due` also when there is no library file, then only about 6 seconds. For `group`
and `due` a file from a newer version or a damaged one is said at once. Only the last click counts: a newer one drops what
still waits, and its line. Reminders use the same way (a reminder of a joined group opens the group it went into).
`panel` still opens only the Finder panel. An unknown link gives a red line.

**Details saves only what changed** (`Library.saveDetails`, `DetailsFields`): Save first reads what came meanwhile, then
compares note, links, due date, repeat and early reminder each with what Details started from, and writes only those that differ.
A new due date always brings its own repeat and early reminder. While library.json cannot be read, or comes from a newer
version, Save writes nothing (no tags, no Finder comment), says so and keeps Details open; groups made there stay with it.
Links are added and taken out one by one when the list changed meanwhile. A note changed on both sides: his text, the other
below it.
Known limit: when Details is saved on a Mac that saw no library file at all, and the library arrives later with its own
record of the same file, the newer record wins as in 0.7: a due date, repeat or pin that only the older one had is lost (note and links are joined).

**Marks**: `checkmark.circle` means only Done; PARAGON task has `text.badge.plus` (was `checkmark.circle`).

**Tests**: `More08Tests` (Details writes only what changed; a cleared date stays cleared on two Macs; odd names through the hand-over and back; finding: id, name, joined twice, removed, several).
Picture run: `shots08` checks `groupLink`, `groupLinkJoined`, `groupLinkGone`.

## 0.8.1 (15), 1 January 2027 — search in every long list

Two lists are used, both with search on top, ready to type in.

- **PickList** (the app's own, as behind "+ Tag" and "+ Group"; several, put on and take off, coloured marks). Now also: a file's right-click › Tags › Choose tags…, and › Groups › Choose groups… (sheet `FilePickSheet09` with Done / esc). A tick means every chosen file has it. Typing a new tag name and ↩ makes it and puts it on; typing an unknown group name and ↩ opens the new-group editor with the files. "New tag…", "New group…", "Copy tags" and "Paste tags" stay in the menus.
- **SearchPick** (`App/Sources/SearchPick.swift`, copied unchanged from AMS-Claude-Rules; also in the Share extension). Used by: filter bar tags (`filterTags`, several, "Without a tag" pinned); Pick a tag / Pick (`rulePickTag`, `folderPickTag`, `nameRulePickTag`, `setPickTag`, `linkPickTag`); Inside for tags (`tagEditInside`, `putInsidePicker`, "At the top" pinned); group Inside (`groupParent`) and tag-set group (`setGroup`), "No group" pinned, the chosen group kept in the list when it is no longer active; `linkPickGroup`; `joinPick` (Join into…, the question follows when the list has closed); `groupCover` ("The picture above" pinned, folder as second line); `groupTemplateMenu` ("Change templates in Settings…" last); `noteTemplate`.
- While a list is open, esc closes only the list and ↩ / ⌘↩ do not save the page behind it.
- Menu bar menus and the Finder right-click tag-set menu stay system menus (they already take typed letters). Move to keeps its short menu of recent folders (at most 5).
- Share sheet: chosen groups and tags are chips under the two buttons; a click takes one off.
- Tests: `Tests/Pick` (search order, new names; scheme "AMS File Mate Tests", no window), Core `KeepingTests`, `Tests/Screen` (scheme "AMS File Mate Screens"; opens a window, run only when the Mac is free).
- Fix round (same version): the "New …" line of the tag/group list always makes the typed name. Each list has its own open flag; Details, the group editor, the tag-set, web-link and Share sheets wait (esc closes the list, ↩ / ⌘↩ do not save) while any of their lists is open. Join into… and a new group from the list open only after the list's sheet is gone. SearchPick 1.1.
