# Development and testing

[ClipboardSnapper](../README.md#documentation)

Run the commands from the repository root.

## Build from source

Pinned stable versions:

| Component | Version |
| --- | --- |
| .NET SDK (LTS) | 10.0.401 (`global.json`) |
| Target framework | `net10.0-windows10.0.26100.0` |
| Windows App SDK / WinUI 3 | 1.8.260921001 |
| Windows SDK BuildTools | 10.0.26100.4654 |
| Architecture | `win-x64` |

On Windows, install the pinned .NET SDK. The Windows XAML/resource build tools
come from NuGet. Visual Studio 2022 with C++ x64 build tools supplies the app-local
Visual C++ redistributable DLLs used by CI; editing the source does not require
Visual Studio. Run these commands from the repository root:

```powershell
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$crt = (Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT" -Directory | Sort-Object FullName -Descending | Select-Object -First 1).FullName
dotnet restore ClipboardSnapper/ClipboardSnapper.csproj --locked-mode -p:Platform=x64 -p:PublishSingleFile=true
dotnet build ClipboardSnapper/ClipboardSnapper.csproj --configuration Release --no-restore -p:Platform=x64 "-p:VCRuntimeDirectory=$crt"
dotnet publish ClipboardSnapper/ClipboardSnapper.csproj --configuration Release --no-restore -p:Platform=x64 "-p:VCRuntimeDirectory=$crt" --output artifacts/publish
dotnet publish ClipboardSnapper/ClipboardSnapper.csproj --configuration Release --no-restore -p:Platform=x64 -p:PublishSingleFile=true "-p:VCRuntimeDirectory=$crt" --output artifacts/single-file
```

`VCRuntimeDirectory` supplies the x64 CRT files **before** publication, so they
are copied into the folder output and embedded in the single-file output. CI
checks the required DLLs and records the runner's redistributable file versions.
A publish without this property does not include those app-local CRT files and
is not the complete downloadable distribution.

Both `SelfContained` and `WindowsAppSDKSelfContained` are enabled. Folder publishing
is the default; the bundle sets `PublishSingleFile=true`,
`IncludeAllContentForSelfExtract=true` and `IncludeNativeLibrariesForSelfExtract=true`.
Debug symbols are embedded for the bundle. Trimming and ReadyToRun remain disabled.
NuGet dependencies are locked in `ClipboardSnapper/packages.lock.json`; Actions
are pinned to commit SHAs. Version pins do not freeze the hosted runner image.

`EnableMsixTooling` enables the XAML/PRI resource targets and SDK single-file
configuration checks; `WindowsPackageType=None` keeps deployment unpackaged.
Folder and bundle modes use separate build/intermediate directories so their
native manifests and resource indexes cannot be reused across publish modes.
The SDK initializes native/resource lookup in the extraction directory. The app
keeps portable user files at `Environment.ProcessPath`'s original directory.
See [Microsoft's WinUI single-file guide](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/unpackage-winui-app#single-file-exe).

## CI validation

The [Windows build workflow](../.github/workflows/build.yml) runs on pushes to
`main`, pull requests targeting `main`, and manual dispatches. Automatic builds
skip documentation-only changes covered by the workflow's `paths-ignore` filters.
It restores locked dependencies, builds Release, publishes with the CRT included,
checks required output files and self-contained .NET configuration, and launches
the published executable. The smoke test checks that the process remains alive,
creates a main window handle, reports the expected title, and loads the .NET CLR
and WinUI native modules from the publish folder. It does not inspect
pixels or verify that a user can see the window. The complete publish folder is
also tested through Windows UI Automation: PNG/JPEG/BMP pixel round trips,
Start/Stop, preview/history, failure details, initial physical window bounds,
maximizing, and narrow layout reflow. This is a UI Automation check rather than a
screenshot or a multi-monitor/high-DPI visual review. Deterministic contract
tests also cover delayed clipboard-read/save
results, queued results, preview success/error races, concurrent/repeated clears,
post-clear captures, file preservation and frozen quality options. Windows tests
exercise the real `BitmapEncoder` at quality 1/90/100 and compare file sizes and
JPEG quantization tables, default 90 and white transparency. UI Automation checks
Clear while monitoring/stopped, fresh successes/failures, unchanged file hashes
and clipboard sequence, and JPEG quality visibility/editing restrictions.
The focused option-lock smoke test observes asynchronous Start with a temporary
configuration-file sharing lock, attempts disabled format/quality automation input
while monitoring and during a real blocked Stop, and checks editing recovery and
the next run's format. A gated real-encoder test checks that an accepted JPEG keeps
its original quantization tables after next-run format/quality edits.
Preference contracts cover persisted defaults, invalid/unavailable and missing
folders, Unicode paths, unrelated INI entries, malformed/read-only/write-failed
configuration and existing-file retention. UI Automation checks manual focus-loss
persistence and Browse selection/cancellation without Start or captures, restores
the path across process restarts from a different working directory, checks the
read-only configuration warning, and verifies persistent fallback to the default.
Image preference contracts cover all formats and quality limits, isolated invalid
value fallback, malformed/duplicate/read-only storage, and concurrent reads/writes
without torn format/quality pairs or lost folder/profile/language settings. Windows
UI Automation checks all format/quality-limit pairs across real process restarts
without captures, PNG/BMP quality retention, rapid edits, Start/Close flushing,
read-only session choices, generation-safe Clear, and external/missing/invalid
startup values without automatic rewriting.
Naming contracts verify all date/time variables, signed/multiple counters, random
variables, preview isolation, invalid Windows names, frozen capture metadata,
suffix gaps and occupied directories, concurrent non-overwriting moves, persistent
preset changes, and concurrent folder/preset configuration writes. Real Windows
encoding checks repeated names in all formats, complete output images and temporary
cleanup. UI Automation exercises explicit New/Duplicate, stable-ID updates and renaming
without prompts, conflicting-name rejection, deletion/cancellation, empty collections,
restart restoration, formula validation, locked monitoring controls,
counter behavior across Clear/Start and preserved files/settings.
Localization contracts check complete Korean keys, OS/explicit/fallback policy,
structured errors with unchanged diagnostics, live notifications, concurrent
language/folder/profile INI writes, malformed/read-only settings, custom JSON packs,
key fallback and malformed-file isolation. Windows UI Automation exercises Korean
controls, help/accessibility, validation and dialogs; PNG/JPEG/BMP saving; language
switches while monitoring with existing history; Clear History, file/clipboard
retention; translated failures with original diagnostics; restart/session-only
language choices; new/edited/removed JSON languages; and Korean narrow-window reflow.
Reload contracts exercise complete INI updates concurrent with repeated loads,
independent invalid/default recovery, folder fallback and live catalog replacement.
Published-app UI Automation checks monitoring/Stop restrictions, focused unsaved
folder/profile confirmation and cancellation, external settings, repeated/read-only
loads without rewriting, retained history/preview/totals/files/clipboard, accepted
save options, pending-write/Clear coordination, language pack changes and Korean
confirmation, and malformed/removed settings recovery.
Both JSON files are required folder-publish contents. CI also publishes the
bundled-runtime EXE and external `lang` folder, then starts them from an isolated
folder with spaces/non-ASCII characters and a different working directory. An
EXE-only startup must report missing external English and exit without settings.
An isolated extraction cache verifies .NET core-library and WinUI module paths,
self-contained runtime configuration and bundled CRT files. Any separately loaded
native CLR/CRT module must also come from that cache; runtime components can be
internal to the single-file host. Cold/repeated launches, external Korean edits,
invalid/removal/restoration fallback, unchanged translation files, the three-entry
portable layout, blocked-extraction diagnostics, cache recreation,
and EXE replacement preserving configuration are checked. The entire feature
suite, including external language packs/reload and single-instance races, runs
against the isolated bundled EXE as well as the folder output.

Both artifacts are uploaded only after these checks pass. CI downloads each
artifact and compares every relative file path and SHA-256 hash with its output,
including file counts. The bundled artifact must contain exactly three files:
`ClipboardSnapper.exe`, `lang/en.json` and `lang/ko.json`. Language files must not
appear in its extracted runtime cache.
These tests use a developer-equipped Windows hosted runner; a clean supported
Windows PC and actual visible-window verification remain manual checks.

Run deterministic session tests on any OS, or include real encoding on Windows:

```powershell
dotnet restore tests/Contracts/Contracts.csproj --locked-mode -p:EnableWindowsTargeting=true
dotnet run --project tests/Contracts/Contracts.csproj --framework net10.0 --configuration Release --no-restore
# Windows only:
dotnet run --project tests/Contracts/Contracts.csproj --framework net10.0-windows10.0.26100.0 --configuration Release --no-restore
```

These contract tests link the production session/queue/encoding source; they do not
require an additional test framework. Delayed operations use explicit completion
gates rather than timing assumptions. The UI Automation test drives the published
application, including a real delayed clipboard owner for Stop/draining and
Clear during acquisition; delayed preview completion is covered by the contract tests rather
than a claim of visual observation during a decode.

No Release publishing, Store registration, signing, or automatic deployment is
configured.

## References

- [Official WinUI app template](https://github.com/microsoft/WindowsAppSDK/tree/main/dev/Templates/Source/ProjectTemplates/Desktop/CSharp/SingleProjectPackagedApp)
- [Windows App SDK self-contained deployment](https://learn.microsoft.com/windows/apps/package-and-deploy/self-contained-deploy/deploy-self-contained-apps)
- [.NET supported operating systems](https://github.com/dotnet/core/blob/main/release-notes/10.0/supported-os.md)
- [Windows App SDK supported Windows releases](https://learn.microsoft.com/windows/apps/windows-app-sdk/support)
