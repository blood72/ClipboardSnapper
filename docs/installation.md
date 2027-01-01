# Windows setup

[ClipboardSnapper](../README.md#documentation)

## Requirements

- An x64 PC running Windows 11 24H2 (build 26100) or 25H2 (build 26200).
  Windows 11 24H2 is the minimum supported desktop release.
  Keep Windows updated and use an edition still in Microsoft support.
  Windows 10 is not included in this app's supported deployment targets.
- An interactive desktop session. ARM64 and x86 builds are not included.
- For the complete-folder artifact, keep every file and subfolder together.
  The bundled-runtime artifact needs its EXE, the external `lang` folder, and a
  writable runtime extraction location. Saving preferences or editing packs beside
  the EXE requires a writable
  application directory, as with the folder edition.

The app is **unpackaged**: no MSIX installation, signing certificate, or Developer
Mode is required. Both artifacts include the .NET runtime, Windows App SDK
runtime, and app-local x64 Visual C++ runtime DLLs. Visual Studio and separate
.NET, Windows App SDK, or Visual C++ runtime installations are not intended to be
required. Windows-provided system components remain OS prerequisites.

CI checks startup on a Windows hosted runner, which already has developer tools
installed. That check does not prove execution on a clean PC or actual on-screen
visibility. Final desktop verification should be performed on the target PC.

## Download and run

1. Open the repository's [Actions tab](https://github.com/blood72/ClipboardSnapper/actions).
2. Select **Build Windows x64** and a successful run for the desired commit.
   To build manually, choose **Run workflow** on the `main` branch.
3. Choose an artifact from that run's summary:

   | Artifact | Contents | Run instructions |
   | --- | --- | --- |
   | **ClipboardSnapper-win-x64-single-file** | One bundled-runtime `ClipboardSnapper.exe` plus external `lang/en.json` and `lang/ko.json`. | Extract the ZIP, keep `lang` beside the EXE, and run it. No companion runtime files or manual runtime extraction are needed. |
   | **ClipboardSnapper-win-x64** | The complete self-contained publish folder. | Extract the entire ZIP, keep all files/subfolders together, and run `ClipboardSnapper.exe`. |

   GitHub requires sign-in and wraps Actions artifact downloads in ZIP files;
   this download wrapper is separate from the app's bundled-runtime packaging.
   Artifacts expire after 14 days. Both are development snapshots until the owner
   declares the formal 1.0.0 release.
4. The app opens in **Ready** with monitoring off. Keep an existing `config.ini`
   and user `lang` folder beside the EXE when replacing it. Do not copy your
   configuration into the runtime cache or overwrite it with test settings.

### Single-file runtime extraction

The bundled EXE uses the Windows App SDK's unpackaged single-file support. It
extracts embedded dependencies automatically before the app starts; it is not a
zero-extraction binary. .NET manages the cache below `%TEMP%\.net` by default,
unless `DOTNET_BUNDLE_EXTRACT_BASE_DIR` is set. First launch or a missing cache
requires extraction; subsequent launches can reuse it. Leave an active app's
extracted files alone. Cache files can be recreated on a later launch after all
instances have closed. Extraction needs disk space for the bundled dependencies;
no installer, administrator privileges or registry setup is added.

Persistent settings and external language packs always use the original
EXE directory, independent of the working directory and extraction cache. English
and Korean are external files in that `lang` folder. After the first successful
launch, the bundled edition has exactly three top-level entries: `ClipboardSnapper.exe`,
`config.ini`, and `lang`. Saved images use the configured folder; the runtime cache
is separate. Keep existing configuration and edited language files when replacing
the EXE between snapshots.
Saved images continue to use the configured save folder. Automatic updates,
compression, trimming and size/startup optimizations are not included.
