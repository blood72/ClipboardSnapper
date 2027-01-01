# Settings and filename rules

[ClipboardSnapper](../README.md#documentation)

## Language and editable translations

On first launch, the app follows the Windows UI language. It tries an available
exact language tag and then its parent tags: `ko-KR` uses `ko`; an unavailable
language uses English. **Language** selects a language immediately, including
while monitoring. The choice is remembered in executable-adjacent `config.ini`:

```ini
[Appearance]
Language=ko
```

An unavailable saved language falls back to English with a warning. A read-only
or otherwise unwritable configuration keeps the choice for this session only and
shows a warning. Changing language preserves monitoring, queued saves, existing
history, preview, paths and profile names. Filename formulas, date variables,
numeric collision suffixes and fixed `yyyy-MM-dd HH:mm:ss` timestamps keep their
existing formatting. Windows-owned dialogs and raw system/library diagnostics
retain their Windows-provided language; file Details also keeps the original
exception information. Repository documentation remains English.

Translations are editable UTF-8 files in **`lang` beside `ClipboardSnapper.exe`**.
Both artifacts ship external `lang/en.json` and `lang/ko.json`; neither pack is
embedded in the executable or runtime bundle. Keep `lang` together with the EXE.
The app never creates, restores or overwrites language files. Files in the runtime
extraction cache are not user settings. Add another language-tag JSON file, such
as `lang/ja.json`, then use **Reload settings** while stopped (or restart the app)
to select it; no app rebuild is required. Added, edited, removed or invalidated
files take effect on the next load. Missing or invalid Korean falls back to
English with a warning when Korean was selected; no hidden Korean copy remains.

A valid `lang/en.json` is required at startup. If it is absent or invalid, startup
reports the file problem and exits before creating a window or settings. During a
session, missing translation keys use the currently loaded English file, then the
English file successfully read at startup. Removing or invalidating English while
running shows a warning on reload and retains that in-memory startup fallback;
restore the file before restarting. There is no embedded English baseline.
Malformed JSON, duplicate keys, invalid language tags and incompatible placeholders
are rejected per file; other language files remain usable. Keep the English file
complete; an unknown/missing English key displays its key as a diagnostic.

**Reload settings** reads configuration and language packs together while stopped;
see [Reload settings](#reload-settings). There is no separate language-only reload command.

See [Translation file guide](translations.md) for the format and examples.
Until formal 1.0.0, migrations between snapshot configuration formats are not
required. Overall UI cleanup and comprehensive visual/DPI review remain a later task.

## Remembered save folder

**Browse** saves the selected folder immediately; a manually entered path is saved
when the path field loses focus. Neither Start nor a captured/saved image is
required. Cancelling Browse keeps the previous selection. The next launch restores
the folder and remains in **Ready**, with monitoring off.

The configuration is portable: `config.ini` lives in the executable's directory,
regardless of the working directory used to launch the app. Keep it alongside the
app when moving or updating the application. The app creates it when a
preference is saved; it is not a required runtime/deployment file.

```ini
[Storage]
SaveFolder=C:\Users\YourName\Pictures\ClipboardSnapper
```

Folder usability is checked during restoration, selection/focus loss and Start.
Missing folders are created if possible. A short-lived probe checks write access
and is removed automatically. Invalid paths, disconnected drives and inaccessible
folders fall back to the current Windows user's `Pictures\ClipboardSnapper`;
the field and saved preference both change to this default, with a warning. If the
default is also unusable, choose another folder before starting. A destination that
becomes unavailable during monitoring still reports save failures; already accepted
images and queued saves keep their original options and are never redirected.

The file uses INI sections and `key=value` entries (UTF-8 on writes); `Storage` and
`SaveFolder` are case-insensitive. Unrelated entries and comments are retained for
future preferences, including updater settings. No updater is implemented here.
Updates use a temporary file in the same directory followed by file replacement.
Brief replacement locks are retried with a bounded delay off the UI thread;
read-only files and persistent permission errors still produce a warning.
An absent configuration uses the default. An unreadable or malformed configuration
uses the default and shows a warning without overwriting the original file.
Malformed section headers/entries and duplicate `SaveFolder` keys are rejected.

Use a writable application folder to remember changes. If `config.ini` cannot be
written, the current usable selection still works for this session and the screen
warns that it was not remembered. The app does not request elevation or silently
move configuration elsewhere. Saved images and clipboard contents are unaffected.
Settings I/O and validation run off the UI thread, separately from clipboard reads
and the image-saving worker; rapid preference updates are serialized.

## Remembered image format and JPEG quality

Changing **Image format** saves immediately. **JPEG Quality** changes are saved
200 ms after the last slider edit, coalescing continuous adjustments off the UI
thread. Start and normal window close await the last pending write. No capture,
Start or separate Save button is required to remember either choice.

```ini
[Storage]
ImageFormat=JPEG
JpegQuality=90
```

These keys share the existing portable `config.ini` with the save folder, profiles
and language. Formats are `PNG`, `JPEG` or `BMP` (case-insensitive); quality is an
integer from 1 to 100. Missing values default independently to PNG and 90. The
quality control is visible only for JPEG; switching to PNG/BMP and back preserves
its remembered value, and non-JPEG encoders ignore it. See [Use the app](usage.md#use-the-app) for when you can change these options.

An unsupported format falls back to PNG; invalid quality falls back to 90, while
the other valid value is retained. These fallbacks show a warning and do not
rewrite the saved values merely by loading them. An unreadable/malformed file or
duplicate preference key uses PNG/90 with a warning and preserves the original
file. An explicit option edit can save corrected values to an otherwise valid
file. Failed writes show a warning and retain the selected values for the current
session; restarting restores the last successfully saved values. Clear History
suppresses late warnings from edits made before the clear without cancelling the
settings write. Unrelated INI entries and comments are preserved.

## Reload settings

Use **Reload settings** under **Save settings** after pressing Stop, or before
starting monitoring. The command is unavailable during monitoring, Start/Stop
transitions, a folder picker, profile operations, or another reload. It never stops
monitoring automatically. It waits for already accepted reads and saves to finish
with their original captured options, then remains stopped.

Reload reads one `config.ini` snapshot for the folder, filename profiles/formula,
selected profile, language and image format/quality, and discovers `lang/*.json`
again. Added, edited, removed or invalid packs take effect without restarting.
The startup and reload paths share the same loader, validation, defaults and
warnings. Missing entries use fresh defaults; invalid individual values use their
normal fallback without keeping stale values. Invalid/unreadable INI uses defaults
with visible diagnostics and preserves the file. The existing unusable-folder
policy still writes its default fallback if possible. Unrelated INI data is kept.

Already submitted configuration writes complete before the read boundary. Avoid
editing files concurrently with outstanding app writes: those writes can still
persist their previously submitted values. During reload, configuration editing
is disabled and late write callbacks cannot restore old controls or notices.
A quality edit still waiting for its debounce, a folder field still being edited,
unsaved profile name/formula, or a failed persistence change requires confirmation:
**Discard and reload** applies file contents without saving those edits; **Cancel**
keeps the current edits/settings. Cancelled slider edits resume their ordinary
background persistence. Focusing the reload command does not first save a pending
folder edit; tabbing away without invoking restores ordinary folder persistence.

Session history, queue history, the preview and completed totals are retained.
The screen can show normal completions while remaining saves drain. Reload does
not clear history, reset filename counters by starting monitoring, delete images
or modify the Windows clipboard. Separately pressing Clear History during reload
keeps its existing generation rules, including suppression of old completion
results and late reload notices. A normal window close waits for an active reload;
closing during reload does not save its discarded/unconfirmed editor contents.
Future preferences must join this common loader when implemented; automatic-update
settings are not implemented in this snapshot.

## Filename formulas and user presets

Open **Filename rules and presets** under **Save settings** while stopped. Enter
a filename-stem **Formula** and inspect its **Example**. The default is
`Clipboard_$YYYY$MM$DD_$hh$mm$ss_$fff`, for example
`Clipboard_20261006_090305_123.png`. The chosen image format adds `.png`, `.jpg` or
`.bmp`; omit the extension from the formula.

The formula notation follows [PowerRename](https://learn.microsoft.com/windows/powertoys/powerrename):

| Variables | Meaning |
| --- | --- |
| `$YYYY`, `$YY`, `$Y` | Full year, last two digits, last digit |
| `$MMMM`, `$MMM`, `$MM`, `$M` | Month name, abbreviated name, padded/unpadded number |
| `$DDDD`, `$DDD`, `$DD`, `$D` | Weekday name, abbreviated name, padded/unpadded day |
| `$hh`, `$h`, `$mm`, `$m`, `$ss`, `$s` | Padded/unpadded hours, minutes and seconds |
| `$fff`, `$ff`, `$f` | Three, first two or first one millisecond digits |
| `${}` | Zero-based counter |
| `${start=10;padding=4;increment=2}` | Counter producing `0010`, `0012`, `0014`, etc. |
| `${rstringalnum=8}`, `${rstringalpha=8}`, `${rstringdigit=8}` | Random alphanumeric, alphabetic or digit strings |
| `${ruuidv4}` | Random version-4 UUID |

Multiple counters use the same accepted-capture index, with independent start,
padding and increment options. Start and increment accept signed 64-bit integers;
padding is 0–255, and random-string lengths are 1–255. These bounds do not override
the final Windows filename-length check. Use `$$` to insert a literal dollar sign.
Unknown expressions, path separators, control characters, reserved Windows
device names and trailing dots/spaces are rejected with an explanation. Components
including the extension must fit within 255 characters. A later suffix that would
exceed the limit is reported as a save failure. Other OS/path errors are also
reported instead of silently changing a rule.

Date variables use **local capture-acceptance time**, fixed before asynchronous
clipboard reads, rather than the later save time or an existing file's creation
date. Month/weekday names use invariant English and the Gregorian calendar.
Numbering starts afresh with each **Start**; Clear History does not reset it.
Rejected or failed captures can leave number gaps. Accepted images retain their
formula, timestamp and index through Stop, preset changes and later monitoring
runs. Viewing examples never advances actual counters or creates/reserves files.
Search/replace, regex renaming and EXIF/XMP variables are not supported.

Use **New Profile** to create a profile from the default filename formula, or
**Duplicate Profile** to copy the selected profile's saved formula into a new
profile with its own ID. Select a profile to restore its saved formula. Edit
**Profile name** and the formula, then choose **Save Preset**: it always updates
that selected profile, including a renamed profile, without an update prompt.
Changing the name never creates a profile. Names must be unique without case
sensitivity; a conflicting name shows an error and never replaces another profile.
New and duplicate profiles receive an available name automatically.

On a fresh start, **Default** is an ordinary editable, deletable profile; there
is no protected built-in entry. **Delete Profile** asks for confirmation and
selects another remaining profile. Deleting the last profile leaves an empty
collection, which stays empty after restart. Choose **New Profile** to continue;
Start, editing, saving, duplication and deletion require a selected profile.
Deleting a profile never deletes images or changes the clipboard or pending saves.
Controls are disabled while monitoring; Stop to edit them.

Profiles are saved immediately when created, duplicated, updated or deleted.
Selecting a profile remembers the selection and formula. The current valid formula
is also remembered on Start and normal close, even if its edits have not been
saved into the selected profile. **Save Preset** is the explicit update action;
Duplicate copies the saved formula, not unsaved editor changes. `config.ini`
stores `[Naming]` entries `Formula` and `SelectedPreset`, and `[NamingPresets]`
entries `Preset.<id>` containing JSON-encoded ID/name/formula records so Unicode,
quotes and INI punctuation round-trip safely. A persisted empty selection with no
profiles stays empty; a fresh configuration starts with an ordinary Default profile.
The file is still optional; no user configuration is bundled in the artifact.
Migration from earlier snapshot settings is not part of this change. Malformed
profile data is preserved with a warning and a usable default. Failed writes leave
changes available
only for the current session,
with a warning; they are not reported as durable.
Folder and preset writes share serialized atomic updates, retaining unrelated INI
entries/comments and the existing save-folder setting.

Existing files and directories are never replaced. If `name.png` is occupied,
the app tries `name (2).png`, `name (3).png`, and so on, choosing the lowest
available name. A fully encoded, uniquely named temporary image is moved into
place without replacement. Concurrent claims retry the next candidate without
re-encoding or exposing a partial final image. The new preset controls have a
practical initial position; final layout and visual polish are a later UI task.
