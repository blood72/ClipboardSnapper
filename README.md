# ClipboardSnapper

ClipboardSnapper saves new images you copy to the Windows clipboard as PNG, JPEG,
or BMP files. The app uses C# and WinUI 3.
See [`ClipboardSnapper/lang/`](ClipboardSnapper/lang/) for the available UI languages.

## Download and run

> **Before 1.0.0**, development snapshots are temporarily distributed through
> GitHub Actions. Each artifact expires 14 days after upload.

Use Windows 11 x64 (24H2 or 25H2). Sign in to GitHub and open a successful
[Build Windows x64 run](https://github.com/blood72/ClipboardSnapper/actions/workflows/build.yml).
Download a development snapshot from **Artifacts** and extract the ZIP.

- `ClipboardSnapper-win-x64-single-file` bundles the runtime in the EXE.
- `ClipboardSnapper-win-x64` includes the runtime as separate files. Keep the
  entire folder together.

Run `ClipboardSnapper.exe`. Keep the complete `lang` folder beside the executable.
When upgrading, preserve your `config.ini` and edited language files.

## First capture

1. Choose a **Save folder** (default `Pictures\ClipboardSnapper`) and image format.
2. Press **Start**, then copy a new image. Clipboard contents from before
   monitoring started are ignored.
3. Check the preview or select **Open Folder** to find the saved file.
   If a save fails, select **Details** in **Recent files**.
4. Press **Stop** before changing save settings. Pending saves finish in the
   background. **Clear History** leaves saved files on disk.

## Documentation

| Guide | Topics |
| --- | --- |
| [Windows setup](docs/installation.md) | Requirements, downloads and runtime extraction |
| [Using ClipboardSnapper](docs/usage.md) | Monitoring, save queue, history and [capture diagnostics](docs/usage.md#capture-diagnostics) |
| [Settings](docs/settings.md) | `config.ini`, language, JPEG quality, [filename formulas and presets](docs/settings.md#filename-formulas-and-user-presets), [reload](docs/settings.md#reload-settings) |
| [Translation files](docs/translations.md) | Language packs, JSON format and examples |
| [Development and testing](docs/development.md) | Build from source, publishing, contract tests and CI |
