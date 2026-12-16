# AMS File Mate — specification

Version 0.2 (2), 16 December 2026. Mac only.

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
| Settings (Finder key on/off, Settings tab) | The app's own defaults | No |
| Last used tags, groups and links (the chips in Details) | The app's own defaults (`recentTags`, `recentGroups`, `recentLinks`); the demo copy uses its own suite `com.schabbauer.AMSFileMate.demo`, emptied at each start | No |

The folder `AMS File Mate` in iCloud Drive is not shown in the app's lists, and nothing can be moved into it.

**Desktop and Documents.** When they are kept in iCloud, `iCloud Drive/Desktop` and `iCloud Drive/Documents` are links
to `~/Desktop` and `~/Documents`. The app treats them as folders of iCloud Drive: a file Finder gives as
`~/Documents/x.pdf` is `Documents/x.pdf` here, and tags and search look in both places. The two link folders can be
opened but never renamed, moved or removed in the app.

### library.json (format 1)

- `format`: 1.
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

Side list (⌘1–⌘6): Start, Folders, Tags, Groups, Recent, Settings. Version line at the bottom of the side list.
Search field on top (⌘F; Esc clears; the Clear button shows "esc").

### Keys (every button shows its key in grey inside it)

| Where | Button | Key |
|---|---|---|
| Everywhere in the window | Side list pages | ⌘1–⌘6 |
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
| Group editor | Find a picture | ⌥⌘F |
| | Remove this group | ⌘⌫ (asks first) |
| | Cancel / Save | Esc / ↩ |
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
- What's new: every version, newest first.

## Colours (one colour, one meaning)

Start indigo · Folders blue · Tags orange (each tag has its own colour: its Finder colour, or one picked by its name) ·
Groups violet (each group has its own colour) · Recent green · Notes brown · Links magenta · Search sky · Settings graphite ·
guide amber · What's new pink · Remove red · a link's Open button full green (his pick). Grey letters in a button = its key.
No teal.

## Known limits (0.2)

- Mac only. No iPhone app yet.
- A file that is in iCloud but not on this Mac: name, tags, notes and links work; it cannot be searched inside.
- Search is by name, tag, group and note; not by the words inside files.
- Tags are read when the app opens and when Read tags again is pressed; a tag given in Finder meanwhile shows after that
  (the file's own row is always up to date after the app comes to the front).
- A new tag's colour can only be set in Finder (until then the app shows a colour picked by its name).
- The links of a file have no keys of their own (Open and Remove are clicks).
- The right-click item needs the app installed in ~/Applications; it was not tried in Finder before 0.2 was installed.
- A file moved in Finder on **another** Mac is found here only if this Mac's own pointer follows it; otherwise "Not found".
- The Finder key needs the app open; nothing restarts it if it is quit.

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
- Tests: `swift test --package-path Core` (rules, joining two Macs, storage, tags on a real temporary file; since 0.2
  `PicksTests`: latest 5, a tag's stable colour, what Rename selects, filtering by typing).
