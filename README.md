# Sequential

Sequential is a macOS image and comic viewer for folders, PDFs, and
archives including ZIP, CBZ, RAR, CBR, and 7z. This development fork is
based on [gideonmay/Sequential](https://github.com/gideonmay/Sequential/tree/b0a32085fa1e1074ada757949307fef0b5904b40).
It requires macOS 27 and Xcode 27 or later.

## Local changes

- Page names use Finder ordering, including ties when sorting by size or date.
  For example, `1.bmp` precedes `01.bmp`, then `001.bmp`, `2.bmp` and `10.bmp`.
- Finder activation uses AppKit. The app no longer requests Apple Events
  automation access. File operations, tags and mounted volumes still use
  the current user's file access. App Sandbox is not enabled.
- The app target omits WebKit, the unused HTML adapter and the disabled
  network loader. Unsupported remote documents finish with a local error.
- Archive reads check the bytes actually returned by the decompressor and
  verify available checksums. The existing limits are 512 MiB per page and
  64 MiB for archive loading previews. These limits do not cap decoded
  image dimensions, total memory use or nested archive processing.
- Thumbnail requests use ImageIO downsampling. Selecting a page or reading
  ahead requests its full resolution even when a thumbnail is in progress.

## Build and test

Run `Scripts/check` from this directory in a logged-in macOS session. It
checks the vendored dependencies, builds an ad-hoc signed Release app in a
temporary directory, checks the signature and entitlements, and tests
archives, tags, page loading, navigation, zoom, delayed actions, preferences
and rendering. Warnings in the app sources and interface files fail the check.
The viewer tests use a separate app identifier and keep windows offscreen.
All fixtures are generated locally. GitHub Actions runs the same command
on macOS 27 for pull requests and pushes to `main`.

Use `Scripts/check --benchmark` to also compare the original and bounded
archive readers on a 48 MiB uncompressed BMP entry. The benchmark reports
median process time and peak resident memory, including process startup.

To keep a build, run the following commands.

```sh
Scripts/verify-dependencies.py
xcodebuild -project Sequential.xcodeproj -scheme Sequential -configuration Release \
  -derivedDataPath DerivedData -disableAutomaticPackageResolution \
  CODE_SIGN_IDENTITY=- ENABLE_USER_SCRIPT_SANDBOXING=YES build
```

The app is in `DerivedData/Build/Products/Release/Sequential.app`. It uses
the same bundle identifier and preferences as the upstream app.
Direct builds in Xcode skip the dependency check. Run
`Scripts/verify-dependencies.py` before building with the Sequential scheme.

The SHA-256 pins cover the relative paths and bytes of vendored XADMaster
and UniversalDetector files, including their Xcode projects. The verifier
ignores Finder metadata and Xcode-generated per-user and workspace folders.
It detects changes relative to the pinned snapshot. Review the source,
provenance, licenses and pin changes together when updating a library.
The pins alone cannot establish that the upstream code is safe.

Sequential builds only the macOS static library (`libXADMaster.a`) from the
vendored XADMaster project. This copy omits the build targets and scripts
for the standalone framework, tools, tests and other platforms. The upstream
sources and test fixtures remain available. Run `Scripts/check` for
Sequential's archive tests.

The vendored XADMaster includes a local patch for macOS 27. Its optional
Finder comment writer uses Foundation file reference URLs and skips
symbolic links. The obsolete Mac extraction source and legacy quarantine
branch using FSRef were removed. Archive timestamps and Finder comment
property lists use current Foundation APIs. The bundled library omits
unused Xee compatibility methods, old archive aliases and the unused
mapped-file constructor. The viewer still reads entries in memory without
sending Finder events.

## Inherited features

- View > Transition: 31 animated page transitions (Core Animation and
  Core Image, eg, Fade, Push, Cube, Page Curl, Ripple, Swirl, Mosaic, Rain)
  and Random, at Fast, Normal or Slow speed, played on every page turn,
  including the Timer slideshow
- View > Background: Ambient (a blurred copy of the image around it),
  Black or the Settings color
- folder depth: choose how many levels of subfolders are included when
  viewing a folder, from Top Level Only to All Subfolders, in the
  File > Open panel, in View > Folder Depth (rescans the open folder) and
  in Settings > Navigation
- folders can be chosen in the File > Open panel again
- File > Tags: Control-1 to Control-7 add or remove a Finder tag (Red,
  Orange, Yellow, Green, Blue, Purple, Gray) of the current image (of
  the archive when the image is in one), Control-0 removes all its tags;
  the info bubble, the thumbnails and the Page menu show the tags as
  colored dots
- the Delete key above the arrow keys (forward delete) moves the current
  image to the Trash and shows the next one
- View > Tag Filter: show only images with a Finder tag (the pages of an
  archive have its tags); also for First/Last and Page Up/Page Down
- Edit > Undo for Move to Trash and tag changes
- View > Two Pages Side by Side (P) for comics
- View > Transition > Ken Burns Effect in Slideshows
- videos (MP4, MOV, ...) in folders are played, also in the slideshow
- folders on network volumes open much faster; archives in a folder are
  only opened when they're needed; the first image of a folder of archives is
  shown much sooner, and ZIP/CBZ archives open faster on slow volumes;
  subfolders and archives are loaded in the background, so the page count
  grows to the total
- the Page menu lists only the 15 pages before and after the current page
  when there are more than 31 (marked "Partial Page List"), so it opens at
  once with thousands of pages
- the next image is read ahead while a page is shown, so page turns and
  slideshows don't wait for slow volumes
- View > Sort > Shuffle Folders and Archives (Control-Command-0): the folders
  and archives in a random order, the pages inside each one in order
- View > Sort > Shuffle All Pages (Command-Option-0): all the pages in one
  random order, across folders and archives (Shuffle keeps each archive's
  pages together)
- Page Down and Page Up go to the next and previous folder or archive
- File > Open Tagged (Command-Option-O) shows the files, folders and
  archives in a folder that have a Finder tag (eg, "Set of the Day"); from
  the command line: `Scripts/sequential-tag "Set of the Day" /Volumes/Comics` shows every
  file, folder and archive in a folder that has a Finder tag (found with
  Spotlight, or by reading the tags when the volume isn't indexed): it makes a
  folder of symbolic links, named "<folder> - <name>", and opens it; a tagged
  folder with tagged items in it shows only those (`-a`: everything). Symbolic
  links in folders are followed: Move to Trash, tags and Show in Finder act on
  the file they point to
- the Keyboard Shortcuts help page lists all shortcuts; Help > Sequential
  Manual explains opening, loading, reading, slideshows, tags, Open Tagged,
  managing files and the sequential-tag command line tool; the same manual,
  with the keyboard shortcuts, is in [docs/Sequential Manual.pdf](docs/Sequential%20Manual.pdf)
  to read offline, with a table of contents, an index, bookmarks and links (made with `swift Scripts/make-manual-pdf.swift`)
- fixed a crash when pressing a key whose menu shortcut has no target

## Source and licenses

- [Development fork](https://github.com/kitsuyui/Sequential)
- [Upstream 2.7.0](https://github.com/gideonmay/Sequential)
- [Modernized Sequential](https://github.com/chuchusoft/Sequential)
- [Original Sequential](https://github.com/btrask/Sequential)
- [History](History.txt) and [licenses](License.txt)
