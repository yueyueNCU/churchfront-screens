# Changelog

All notable changes to Churchfront Screens are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## Unreleased

### Added
- Pick which two channels of a sound input go to the stream and recordings, as left and right. It shows for an input with
  more than two, such as a console on USB, under Stream, Setup and Settings, Audio, and is remembered for each input. All
  the channels used to be sent, and ffmpeg's encoder refuses 32 of them, so the stream didn't start. Until you
  pick, channels 1 and 2 are sent. Inputs of one or two channels are sent as before.
- The Next monitor shows the main screen as it will look once Next is pressed: the background that carries on from an
  earlier slide, overlays, the message, the look and its lower third, and what the slide's own actions change. It used to
  show the slide alone over a checkerboard. A video or camera that isn't playing yet shows as a still, and actions after
  a wait aren't counted.
- Import ProPresenter playlists, in the import window: tick the playlists to bring in, from ProPresenter's own files, so it
  doesn't have to be open. Each keeps its order, headers, folder and the arrangement picked for each song. Presentations
  that aren't in the library yet come along looking as they do there, once you say what their libraries hold. A playlist
  already here by name is passed over, or updated. An item that can't come in stays as a placeholder in its place, and is
  listed at the end.
- Playlists made from a ProPresenter template come in with their presentations. They were read as empty placeholders,
  also when Claude imported a workspace, which now keeps each song's arrangement too.
- Stage layout items have the theme editor's text settings: font, weight, italic, alignment, capitals, line and letter
  spacing, outline, shadow, glow, gradient, a box behind each line, lists and scrolling, and a background behind the
  item. They work on clocks, timers and words with chords too, where they make sense. The settings scroll beside the
  canvas, which stays in view. Layouts from before draw as they did. Words with chords follow the
  alignment set for them, and all caps no longer changes the chords.
- Words that fill themselves in work in every text: messages, the message to the stage, slide notes, overlays and a new
  stage layout item, Custom text, which can show a song's name or the slide's number. One Insert menu offers all of them,
  also the date, the day and timers in a theme's text box. Renaming a text box reaches them too. A message that already
  had a field with such a name, like {Title}, still asks for it, and its page can change that. An older app would turn
  Custom text into a clock, so the library format is version 8.
- Import a ProPresenter library can keep each of its libraries as a folder in the Library: tick Keep as a folder beside
  the type. Its presentations go in a folder with the same name, made if there isn't one, and importing again uses the
  same folder. The type is still chosen as before and still picks the theme. Presentations passed over, because one
  with the name is here already, stay where they are.
- Folders of your own in the Library, beside the sections for each type. Make one with + or from a presentation's
  Folder menu, then drag songs and presentations onto it or pick it in the Folder menu. A presentation in a folder is
  listed there instead of under its type, and its type still picks its theme and how it plays. The folder's + makes a
  new presentation in it, and its ⋯ menu renames or deletes it; deleting a folder keeps what was in it. Dragging one onto
  a type's heading takes it out of its folder as that type. Claude reads and changes folders too. An older app would
  empty the folders when saving, so the library format is version 7.
- Props come in with a ProPresenter library. The props its slides show, such as a song's name over every slide, become
  overlays with the same place, font, size and color, and go up and come down where they did, also when a macro did it.
  Bringing in more songs doesn't make them twice and keeps what you changed, unless you choose to update. A prop that only
  shows a camera, and props none of the presentations use, are listed and left out.
- Words that fill themselves in, such as {title}, work in overlays too. They follow the slide on screen and go away with it. A
  screen with a theme or lower third of its own, such as the stream, leaves them out, unless its theme has a text box with their name.
- An action that shows an overlay and leaves it up when it already is, beside the one that turns it on and off.
- A presentation that is set to a theme keeps the theme as it was then. Changing the theme later, or deleting it, no longer
  changes presentations already made. When the theme has changed since, Update to the theme appears beside the
  presentation's theme and uses it as it is now, and the theme's own page can update every presentation set to it at once.
  A layout picked later comes in as it is when it is picked, and picking one keeps the theme too. Presentations that were
  never given a theme still follow the one chosen for their type, and a lower third or stream theme still changes
  everywhere. Presentations from before keep the theme as it is when this version first opens the library.
- Words on a slide that fill themselves in: {title} (the presentation's name), {slide} and {slides} (its number and how many
  there are), {playlist} (the playlist's name) and {header} (the playlist header it is under), and {next:Name}, the next
  slide's text with that text box's name. {video} counts down the video playing, in any text. They are in the Insert menu
  beside the time and timers. Renaming a song changes its title on every slide.
- A theme's text box can show words of its own on slides that have nothing for it, such as {title} at the top of every song
  slide. A slide without other words stays blank. ProPresenter themes come in with their linked names and slide numbers.
- Import a ProPresenter library, in the import window, brings presentations in as they look there: every text box with its
  name, place, font, size, color, outline and shadow, pictures on slides, and a copy of each background in the library.
  Linked names and slide numbers still fill themselves in. You say what each library holds (songs, scripture and so on),
  since the files don't. Presentations already here are passed over, or updated and kept in their playlists. At the end it
  lists files that weren't found, fonts this Mac doesn't have, and what isn't brought in, such as macros. Files
  dropped on the window still follow the theme of their type.
- A lower third, a stream theme and the stage leave out text that only fills itself in, such as the song's name over every
  verse, unless they have a text box for it.
- ProPresenter themes can be imported, from the import window, which shows every theme in the folder to pick from. Each
  comes in as one theme with all its layouts: their text boxes, fonts, sizes, colors, outlines, shadows, positions and
  backgrounds. Pictures are copied into the library, and found even if the themes were made on a Windows computer. What
  couldn't come in (a camera, a shape, a color behind a text box) and fonts this Mac doesn't have are listed
  before importing. Which text box takes the words, and which hold another language, isn't in ProPresenter's files: the
  window shows its guess for the first, asks for the second, and remembers both for next time. A theme can be replaced by
  a newer version of itself, and what uses it stays on its layouts.
- Dark words on a clear background are shown on gray in theme and layout previews. They couldn't be seen.
- A theme can have more than one layout, such as a title page, one language and two. A presentation has the layout its
  slides use, and a slide can use another, each with its own text boxes, style and background. A screen with a theme of its
  own uses its layout with the same name, or its main one. Playlist files carry them. Themes, songs and slides made
  before look as they did. Layouts are added, named, ordered and deleted under the preview in Looks, Themes and Stage.
  The presentation's layout is beside its theme. A slide's is in the editor and on its right-click menu, and Slide
  layouts… sets several slides at once. These are there once a theme has a second layout, and show each layout with the
  slide's own words. Changing a presentation's theme keeps its layouts where the new theme has the same names.
- A theme can have more than one text box, each with a name. A slide's text goes in the box with the same name, in
  whichever theme a screen uses, so the room can show two languages while the stream shows one. When a slide lacks the
  main language, another takes the main box. Titles and references without a box join the main text, or are left out if
  the theme says so. Themes and slides made before look as they did.
- A lower third, and the current and next text on a stage layout, can show one of a slide's texts instead of all of them,
  such as one language of two. A lower third can have a second language on its second line, and a stage layout can have
  one item for each. A slide without the language shows the one it has, once.
- The Bible window can put a second translation on the same slides. Both are cut at the same verses, each goes in its own
  text box, and the reference, in the first translation's language, in another. It can make a theme for them.
- "Only text with this name" on a theme's main text box, a lower third or a stage layout's text: a slide without that text
  leaves it empty, instead of showing another language, a title or a reference there.
- Lyrics coming in (text files, pasted, Planning Center) can name their sections in Chinese (主歌, 副歌 2, 第一節), in 【】
  or with a full-width colon, and number their verses (1. 2.). The sections get the colors the English ones have.
- Text files in Big5 are read. They came in as the wrong characters.
- The Bible window imports other translations from a file the church has: a table with a row for each verse, or the
  app's own JSON. They are kept in the library's Bibles folder and picked in the Bible window; the `bible` command and
  Claude's bible tool use the picked one, and the tool can name another. No new Bible text comes with the app.
- The Bible window has menus for the book, chapter and verses, beside typing the reference.
- Bible references can be typed with Chinese book names and short forms (約 3:16, 林前 13:4-7, 太3章5-6節) and full-width digits and
  punctuation, in any translation. Chinese verses are joined without spaces and split at Chinese punctuation.
- The app is in Traditional Chinese (Taiwan) as well as English: menus, windows, settings, alerts and the phone remote.
  It opens in English; pick Chinese, or the same language as the Mac, in Settings, General, Language. A change shows
  the next time the app opens; Relaunch Now beside it does that, after asking. Names people give things, section names
  (Verse, Chorus), command words, the activity log and the Claude tools stay as they are.
- `Tools/dev/check_translations.py` finds text without a translation. CI runs it.
- The library records the version of its format (`schemaVersion` in show.json). An older library is upgraded step by
  step when it opens, after its files are copied to Backups as they are. The last 10 of these backups are kept
  apart from the 30 daily ones. An upgrade that is interrupted is undone from that backup and started over.
- A library saved by a newer version of the app opens without saving, or the app can quit; it is never saved over. The
  same goes for a library that can't be read, backed up or upgraded.
- The app says at launch, and in Settings, Library and Backups, what in the library couldn't be read: a damaged
  show.json, presentation files by name, and entries left out of a list.
- Restoring a backup and importing a playlist file upgrade what an older version made and refuse what a newer one made.
  Playlist files now record the format too.

### Changed
- This copy of the app is called KNC Screens and keeps everything it saves apart from Churchfront's own, so a Mac can have
  both and neither writes over the other. The library is in Documents/knc_screens and recordings in Movies/knc_screens.
  Settings, saved keys, working files, logs and the Claude connector are its own too. A library in Churchfront's folders is
  not opened by itself. Inside the app, it is still called Churchfront Screens.
- KNC Screens has an icon of its own, an orange screen with a K whose stem is a cross, so it is easy to tell apart from
  Churchfront Screens in the Dock and in Finder.
- A comma separates Bible passages as a semicolon does ("Matthew 3:5,8", "John 3:16, Psalm 23"). What came after one
  was left out without a word.
- When show.json is there but can't be read, nothing is saved, where before presentations still were.
- A backup isn't restored when a backup of the library as it is now can't be made first.

### Fixed
- Streaming works with ffmpeg 9.1, which Homebrew installs now. It refused an option the app gave for the picture and the
  sound coming in, so every stream stopped as soon as it started.
- Videos play inside a box on the stream, recordings, NDI and DeckLink: another screen shown small, the current slide, or a
  clip filling an object, also on overlays. The box had the words and pictures without the video. A stage screen's Screen
  output and Current slide items play it too, and Current slide plays on a stage display as well, where it was a still. The
  next slide stays a still. Inside a box a new video cuts in, without the fade.
- With a long playlist open, a jump to a far item could leave the live slide out of view, and could stop the window from
  answering. The place of every slide is now worked out before it is drawn, so a jump goes straight there. Changing the
  slide size or the window keeps the same slides in view.
- A stream program that quits while streaming (a wrong key, a lost connection) no longer closes the whole app, and with
  it the screens and a recording. The stream stops and says why.
- Two stage screens with the same name no longer crash the app when Claude reads what's live. Macros or overlays with the
  same id in a show file no longer crash it when a controller asks for its list.
- A timer with an enormous number no longer crashes the app, or keeps the show from saving. Minutes stop at 60,000.
- Moving and sizing items in a stage layout lagged behind the mouse and shook. They now follow it exactly. The stage
  screens take the new place when the mouse lets go, and a whole drag is one change to the show.
- A clock, date or timer in a slide's words ({time}) is filled in on stage text too. It showed the braces.
- Saving could write over a presentation file that couldn't be read, or one of two files with the same id, when a
  presentation had the same name.
- Entries that couldn't be read were lost at the next save. The files are copied to Backups first.
- A damaged show.json that couldn't be moved aside was saved over.
- A read-only open (the screens engine, or a library another Mac has open) no longer moves a damaged show.json aside or
  makes folders.
- Claude no longer opens the app by starting up or beginning a new chat. The connector (0.2.2) lists its tools from
  the open app, the copy saved last time, or a copy packaged with it; only using a tool opens the app.

## 0.2.0 - 2026-12-01

### Added
- MIDI note map: notes select playlists and items, fire slides, clear layers and run macros.
- Presentation API: answers the requests documented for ProPresenter's network API on a port of its own, so
  playback and show apps built for that API can drive the app.
- Follow ProPresenter: shows the slide ProPresenter has live, read through its published API.
- `Tools/dev/run_selftests.sh`, contributor docs and a CI build.

### Changed
- Self-tests are compiled into debug builds only.
- The app's folders and NDI outputs use its name: a new library goes in Documents/Churchfront Screens, recordings in
  Movies/Churchfront Screens, and NDI outputs appear as "Churchfront Screens <name>". A Mac with an existing
  CueScreens folder keeps using it, so no library or recording moves. NDI receivers set up for "CueScreens <name>"
  need to pick the new source name once.
- NDI loads only the shared NDI runtime (installed from ndi.video; it comes with the free NDI SDK for Apple), not
  copies inside NDI's own apps. A Mac with only NDI Tools needs the runtime installed once. Screen Setup links to
  ndi.video next to the NDI output.
- The Chord Charts folder is the folder last picked a chart from, or Documents/Chord Charts, instead of a fixed
  company folder.
- The packaged app and the Claude connector include LICENSE and NOTICE; Settings, About opens them. NOTICE gives the
  KJV text's source and says it isn't public domain in the United Kingdom.
- CI runs the main self-test suite on every pull request.
- Release builds no longer carry the path of the folder they were built in.

### Security
- The new integrations are off in a new library, reach other computers only through Setup > Network, and can't be
  switched on by the Claude connector.
- The web remote keeps its password for the open tab only, not in the browser for good, and an address that gets the
  password wrong five times in a minute is refused for a minute.
- Churchfront Sync over UDP carries only playback position (song, section, transport). Cue and command messages,
  which act on the screens, need a TCP connection, since a UDP sender's address can be faked.
- Apps found on the network by Bonjour (Churchfront Sync playback apps, Churchfront Tracks show feeds) are judged by
  the address they reach, against Setup > Network, before anything they send is acted on or they get slide text.
  Apps on this Mac always pass, whether Bonjour finds them on loopback or the Mac's own network address.
- Changing Setup > Network closes open connections the new setting no longer allows (control ports, Sync and
  Churchfront Tracks).
- Network commands are refused when what they do would put another app's window or a camera on screen, however
  they're worded ("go to camera", a media bin item, a canvas command). Macros and text mappings set up here still can.
- Every connector tool that reads a file back to Claude (import, chord charts, audio timing, documents) asks first
  for a path outside the usual document folders.
- A macro or slide action Claude adds that sends RossTalk asks first, like HTTP, TCP, UDP and OSC. Every action type
  now says whether it sends off this Mac, so a new one can't be missed.
- The Churchfront Tracks address set by hand is the operator's setting; Claude can set it only with a yes.
- Sync, Churchfront Tracks and connector messages have a size limit, and Sync takes at most 32 connections.
- The web remote's password is kept in the keychain (moved from the app's preferences on first launch).
- Release builds ignore the Planning Center test settings (`CUESCREENS_PCO_BASE`, `CUESCREENS_PCO_TOKEN`), so
  Planning Center credentials only ever go to Planning Center.

## 0.1.0

- First public release.
