# BFM-Export

A PowerShell script that exports your print library from **Bambu Farm Manager (BFM)** with its real file names and folder structure, ready to import into [Bambuddy](https://github.com/maziggy/bambuddy).
Although migration to Bambuddy was the original purpose, the script could also be used to produce zipped backups of the BFM file repository (please note the zipped file structure uses Linux forward slashes, not Windows back slashes).

> [!WARNING]
> I wrote this script as a one-off for my own use, to move my library from BFM to Bambuddy. **No support is offered**, and it may not suit your setup or later versions of BFM. **Use it entirely at your own risk.** The script only reads from BFM and copies files, but please back up your data and read the script before running it.

## Why it exists

BFM stores each uploaded file in a numbered folder (`f3mf_54507`, `f3mf_54506` and so on) under:

```
C:\Program Files\Bambu Farm Manager Server\assets\3mf
```

The names and folders you see in BFM aren't visible on disk. Each numbered folder does contain an `f3mf_descriptor.json` holding the file's original name (`f3mf_display_name`) and its full folder path (`folder_name`, for example `Wall Mounts/Amazon`). This script reads those descriptors and rebuilds the library properly.

## What it does

- Reads `f3mf_descriptor.json` in every `f3mf_*` folder.
- Recreates the folder tree, including nested folders.
- Copies each print file in under its original name, keeping the original modified date.
- Adds the BFM ID to duplicate names instead of overwriting (for example `Part - 53538.3mf`).
- Puts files with no folder in `_Unfiled`.
- Skips folders with no descriptor. These are usually files already deleted in BFM.
- Writes a CSV log of every file copied or skipped.
- Optionally builds a ZIP with forward-slash paths, so Bambuddy (which runs on Linux) keeps the folder structure on import.

It **never** moves, changes or deletes anything in BFM's folder.

## Requirements

- Windows, with Windows PowerShell 5.1 or later
- Read access to the BFM Server folder

## Usage

Download `Export-BFM-Library.ps1`, open PowerShell in the folder where you saved it, and run the steps below.

**1. Dry run (recommended).** Copies nothing and writes what it would do to `BFM-Library-dryrun.csv` on your Desktop:

```powershell
powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1 -WhatIf
```

**2. Export and build the ZIP.** Creates `BFM-Library` and `BFM-Library.zip` on your Desktop, plus `BFM-Library-log.csv`:

```powershell
powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1 -Zip
```

**3. Rebuild only the ZIP** from an existing export, without copying everything again:

```powershell
powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1 -ZipOnly
```

### Parameters

| Parameter | Default | Description |
| --- | --- | --- |
| `-Source` | `C:\Program Files\Bambu Farm Manager Server\assets\3mf` | BFM's file store |
| `-Output` | `%USERPROFILE%\Desktop\BFM-Library` | Where the rebuilt library is written |
| `-WhatIf` | off | Dry run: logs what would happen, copies nothing |
| `-Zip` | off | Also creates `<Output>.zip` after exporting |
| `-ZipOnly` | off | Only (re)builds `<Output>.zip` from an existing export |

## Importing into Bambuddy

1. In Bambuddy, open the **File Manager**.
2. Upload `BFM-Library.zip` with **Preserve folder structure from ZIP** ticked.
3. Compare Bambuddy's file count with the dry run's count to confirm nothing was missed.

## Notes

- Empty BFM folders aren't recreated, because the script only creates folders that contain a file.
- Tested once, against my own BFM installation in December 2026. Your mileage may vary.

## Licence

Provided as-is, without warranty of any kind. See the warning at the top.
