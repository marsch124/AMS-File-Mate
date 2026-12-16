# AMS File Mate — specification

Version 0.1 (1), 16 December 2026. Mac only.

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
Search field on top (⌘F; Esc clears).

### Start
- Groups as coloured tiles (name, picture, number of files); button New group (⌘N).
- Tags as tiles in the tag's Finder colour (a tag with no colour: graphite, hollow tag mark); the 12 most used, and a
  button "All N tags" when there are more.
- Recent files: the last 8. Click = Details. Right-click = the file menu.

### Folders
- All of iCloud Drive, one folder at a time: folders first, then files, by name. Hidden files are left out.
- A line of names (iCloud Drive › …) goes back up. Button Show in Finder.

### Tags
- Every tag found on a file in iCloud Drive, with the number of files. Button Read tags again.
- Click a tag: every file that carries it.
- Tags are found through the Mac's own search index (Spotlight) when the app opens, plus every file the app knows.

### Groups
- Every group as a tile. Click: its files, in the order added.
- Add files (file chooser) or drag files from Finder onto the tile or the page. Files outside iCloud Drive are refused
  with words.
- Edit group: name, colour (12), picture (30), Remove this group (asks first; the files stay).
- Take out of group takes the selected files off the list only.

### Recent
- The last 60 files opened, tagged or noted in the app, newest first.

### Search
- Every word typed must be in the file's name, a tag, a group or the note.
- First what the app knows by heart, then names from the whole of iCloud Drive through the Mac's search index
  (at most 300).

### A list of files
- A row: icon, name, up to 3 tags, note mark, link mark, cloud mark, up to 2 groups, the folder's name.
- Select one or more rows and the buttons appear: Details (⌘I), Open (↩ / double-click), Show in Finder, Rename (one
  file), Move, Take out of group (on a group page), Remove.
- Right-click: the same, plus Tags (click = on or off for all selected) and Groups (the same).
- Double-click a folder: goes inside.

### File work
- **Rename**: no `/` or `:`, not empty, no leading full stop, at most 240 letters. Never onto a name that exists.
- **Move**: choose a folder in iCloud Drive. Never overwrites; a folder cannot go into itself.
- **Remove**: asks first; the file goes to the Mac's Trash. Its record is marked removed and it leaves its groups.
- After a rename or move in the app, the record, everything inside a moved folder, and links that point there follow.
- After a rename or move **in Finder**, the app finds the file again through the Mac's pointer when it comes to the
  front. If it cannot, the row says "Not found".

## Details (sheet in the window, and the Finder panel)

- Tags: pills with a small cross (take off); + Tag lists known tags and Finder's seven colour tags; New tag… types one.
  A new tag has no colour until given one in Finder. Tags are written the Mac's own way and the colours are then put
  back (the Mac's own way forgets them): a tag keeps the colour it had on the file, a tag new to the file gets the
  colour the app has seen for that name.
- Groups: pills with a cross; + Group lists groups; New group… makes one (it goes again on Cancel).
- Links (one file only): + Link › A file…, A folder… (must be in iCloud Drive), A web page or app link… (address and
  optional name). `example.com` becomes `https://example.com`; any `name://…` address is an app link
  (`amspara://` is shown as "PARAGON link"). Open and Remove per link; a linked file that is gone says "Not found".
- Note (one file only): plain text; Enter makes a new line.
- Cancel (Esc) changes nothing. Save (⌘↩) writes tags to the files and the rest to library.json.
- Several files: shows the tags and groups all of them share; what is added goes on all, what is taken off comes off all.

## The Finder key

- ⌃⌥G from any app (while AMS File Mate is open; its window may be closed): asks Finder for its selection and opens
  the small floating panel near the mouse with Details for those files.
- Nothing selected, files outside iCloud Drive, or no permission to ask Finder: the panel says so in words
  (with a button to System Settings for the permission).
- Settings › General: switch for the key; a red line if another app holds ⌃⌥G.
- Check link (no key needed): `amsfilemate://panel`. Pages: `amsfilemate://page/<start|folders|tags|groups|recent|settings>`.

## Settings

- General: Finder key switch; Open when the Mac starts (off at first); tag count and Read tags again; where things are
  kept, with Show the file in Finder.
- How it works: five parts, each one picture (day and night, invented values) with numbered circles and one-sentence
  lines; click a picture to see it bigger; "Signs in this app".
- What's new: every version, newest first.

## Colours (one colour, one meaning)

Start indigo · Folders blue · Tags orange (each tag's dot = its Finder colour) · Groups violet (each group has its own
colour) · Recent green · Notes brown · Links magenta · Search sky · Settings graphite · guide amber · What's new pink ·
Remove red. No teal.

## Known limits (0.1)

- Mac only. No iPhone app yet.
- A file that is in iCloud but not on this Mac: name, tags, notes and links work; it cannot be searched inside.
- Search is by name, tag, group and note; not by the words inside files.
- Tags are read when the app opens and when Read tags again is pressed; a tag given in Finder meanwhile shows after that
  (the file's own row is always up to date after the app comes to the front).
- A new tag's colour can only be set in Finder.
- A file moved in Finder on **another** Mac is found here only if this Mac's own pointer follows it; otherwise "Not found".
- The Finder key needs the app open; nothing restarts it if it is quit.

## Tools

- `Tools/install.sh` builds from nothing, checks the version matches What's new, installs to `~/Applications`, opens it.
  `--build-only` stops after the build.
- `Tools/pictures.sh` runs the built app with `-pictures <folder>`: an invented iCloud Drive in a temporary folder
  (never the real one), every screen by day and night; `guide-*` go into the app.
- `-demo` (and `-night`) open the app on the invented folder.
- `Tools/make-icon.py` draws the app icon (flat blue, white hand-drawn folder with a tag).
- Tests: `swift test --package-path Core` (rules, joining two Macs, storage, tags on a real temporary file).
