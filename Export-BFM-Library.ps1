<#
  Export-BFM-Library.ps1
  Rebuilds Bambu Farm Manager's library with real folder and file names,
  using the f3mf_descriptor.json found in each f3mf_XXXXX folder.

  - Recreates nested folders (folder_name such as "Wall Mounts/Amazon").
  - Only READS from BFM's folder; everything is COPIED to the output folder.
  - Writes a CSV log of every file (and anything skipped).
  - Optionally builds a single ZIP ready to upload to Bambuddy.

  Usage (PowerShell):
    powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1
    powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1 -WhatIf   # dry run, copies nothing
    powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1 -Zip      # also create BFM-Library.zip
    powershell -ExecutionPolicy Bypass -File .\Export-BFM-Library.ps1 -ZipOnly  # just (re)build the ZIP from an existing export
#>
[CmdletBinding()]
param(
    [string]$Source = "C:\Program Files\Bambu Farm Manager Server\assets\3mf",
    [string]$Output = "$env:USERPROFILE\Desktop\BFM-Library",
    [switch]$Zip,
    [switch]$ZipOnly,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'

function Get-SafeName([string]$name, [string]$fallback) {
    if ([string]::IsNullOrWhiteSpace($name)) { return $fallback }
    $invalid = [IO.Path]::GetInvalidFileNameChars()
    $clean = -join ($name.ToCharArray() | ForEach-Object { if ($invalid -contains $_) { '_' } else { $_ } })
    $clean = $clean.Trim().TrimEnd('.')
    if ([string]::IsNullOrWhiteSpace($clean)) { return $fallback }
    return $clean
}

# Builds a ZIP with forward-slash paths so Linux apps (Bambuddy) see the folders.
# (Windows PowerShell's built-in ZipFile.CreateFromDirectory writes backslashes.)
function New-PortableZip([string]$folder, [string]$zipPath) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path $zipPath) { Remove-Item $zipPath }
    $root = (Resolve-Path $folder).Path.TrimEnd('\') + '\'
    $zip = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
    try {
        $files = Get-ChildItem -Path $folder -Recurse -File
        foreach ($f in $files) {
            $entryName = $f.FullName.Substring($root.Length).Replace('\', '/')
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $entryName, 'Optimal')
        }
    } finally { $zip.Dispose() }
    Write-Host "ZIP created: $zipPath ($($files.Count) files)"
}

if ($ZipOnly) {
    if (-not (Test-Path $Output)) { throw "Output folder not found: $Output - run the export first." }
    New-PortableZip $Output "$Output.zip"
    return
}

if (-not (Test-Path $Source)) { throw "Source folder not found: $Source" }
if (-not $WhatIf) { New-Item -ItemType Directory -Force -Path $Output | Out-Null }

$log = New-Object System.Collections.Generic.List[object]
$folderIds = @{}   # folder_name -> set of folder_ids (to spot same-named folders)
$copied = 0; $skipped = 0

$dirs = Get-ChildItem -Path $Source -Directory -Filter 'f3mf_*' | Sort-Object Name
Write-Host "Found $($dirs.Count) f3mf folders in $Source"

foreach ($dir in $dirs) {
    $descPath = Join-Path $dir.FullName 'f3mf_descriptor.json'
    if (-not (Test-Path $descPath)) {
        $log.Add([pscustomobject]@{ Id=$dir.Name; Status='SKIPPED - no descriptor'; Folder=''; FileName=''; Source=''; Destination='' })
        $skipped++; continue
    }

    try {
        $info = (Get-Content -Raw -Encoding UTF8 $descPath | ConvertFrom-Json).f3mf_info
    } catch {
        $log.Add([pscustomobject]@{ Id=$dir.Name; Status="SKIPPED - unreadable descriptor"; Folder=''; FileName=''; Source=''; Destination='' })
        $skipped++; continue
    }

    # The print file: prefer a .3mf, otherwise the largest non-JSON file
    $file = Get-ChildItem -Path $dir.FullName -File -Filter '*.3mf' | Sort-Object Length -Descending | Select-Object -First 1
    if (-not $file) {
        $file = Get-ChildItem -Path $dir.FullName -File | Where-Object { $_.Extension -ne '.json' } |
                Sort-Object Length -Descending | Select-Object -First 1
    }
    if (-not $file) {
        $log.Add([pscustomobject]@{ Id=$info.id; Status='SKIPPED - no print file'; Folder=$info.folder_name; FileName=$info.f3mf_display_name; Source=$dir.FullName; Destination='' })
        $skipped++; continue
    }

    # folder_name holds the full BFM path, e.g. "Wall Mounts/Amazon" - rebuild each level
    $segments = @()
    if (-not [string]::IsNullOrWhiteSpace($info.folder_name)) {
        $segments = $info.folder_name -split '[\\/]' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                    ForEach-Object { Get-SafeName $_ '_' }
    }
    $folderName = if ($segments.Count -gt 0) { $segments -join '\' } else { '_Unfiled' }
    $displayName = if ($info.f3mf_display_name) { $info.f3mf_display_name } else { $info.f3mf_name }
    $fileName = Get-SafeName $displayName $file.Name
    if (-not [IO.Path]::GetExtension($fileName)) { $fileName += $file.Extension }

    if (-not $folderIds.ContainsKey($folderName)) { $folderIds[$folderName] = @{} }
    $folderIds[$folderName][[string]$info.folder_id] = $true

    $destDir = Join-Path $Output $folderName
    $dest = Join-Path $destDir $fileName

    # Duplicate names in the same folder: append the BFM id
    if ((Test-Path $dest) -or ($log | Where-Object { $_.Destination -eq $dest })) {
        $base = [IO.Path]::GetFileNameWithoutExtension($fileName)
        $ext  = [IO.Path]::GetExtension($fileName)
        $dest = Join-Path $destDir ("{0} - {1}{2}" -f $base, $info.id, $ext)
    }

    if (-not $WhatIf) {
        New-Item -ItemType Directory -Force -Path $destDir | Out-Null
        Copy-Item -LiteralPath $file.FullName -Destination $dest   # keeps original modified date
    }
    $copied++
    $log.Add([pscustomobject]@{ Id=$info.id; Status=($(if ($WhatIf) {'WOULD COPY'} else {'COPIED'})); Folder=$folderName; FileName=[IO.Path]::GetFileName($dest); Source=$file.FullName; Destination=$dest })
}

$logPath = if ($WhatIf) { "$env:USERPROFILE\Desktop\BFM-Library-dryrun.csv" } else { "$Output-log.csv" }
$log | Export-Csv -NoTypeInformation -Encoding UTF8 -Path $logPath

Write-Host ""
Write-Host "Files $(if ($WhatIf) {'to copy'} else {'copied'}): $copied"
Write-Host "Skipped: $skipped"
Write-Host "Folders: $($folderIds.Keys.Count)"
Write-Host "Log: $logPath"

$shared = $folderIds.GetEnumerator() | Where-Object { $_.Value.Count -gt 1 }
if ($shared) {
    Write-Warning "These folder paths match more than one BFM folder id. Their files have been merged into one folder:"
    $shared | ForEach-Object { Write-Warning "  $($_.Key)  (BFM folder ids: $($_.Value.Keys -join ', '))" }
}

if ($Zip -and -not $WhatIf) { New-PortableZip $Output "$Output.zip" }
