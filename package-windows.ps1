#Requires -Version 7.0
# Package the two files already built by .\dev.ps1 -Build. No downloads.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
if (-not $IsWindows -or -not [Environment]::Is64BitProcess) {
    throw 'Run this script with 64-bit PowerShell 7 on Windows.'
}
$tools = Join-Path $PSScriptRoot 'tools/windows'
$dist = Join-Path $PSScriptRoot 'dist'
$build = Join-Path $PSScriptRoot '_build/windows'
$name = 'MoonKara-Windows-x64'
$folder = Join-Path $dist $name
$zip = Join-Path $dist "$name.zip"
foreach ($file in 'MoonKara.exe', 'MoonKara.html') {
    if (-not (Test-Path -LiteralPath (Join-Path $dist $file) -PathType Leaf)) {
        throw "Missing dist/$file. Run .\dev.ps1 -Build first."
    }
}

# Use the .NET Framework compiler shipped with Visual Studio Build Tools.
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
if (-not (Test-Path -LiteralPath $vswhere)) { throw 'Install Visual Studio Build Tools with MSBuild and Roslyn.' }
$csc = & $vswhere -products '*' -find 'MSBuild\*\Bin\Roslyn\csc.exe' | Select-Object -First 1
if (-not $csc) { throw 'Could not find the Roslyn C# compiler in Visual Studio Build Tools.' }
$icon = Join-Path $build 'MoonKara.ico'
$launcher = Join-Path $build 'MoonKara Studio.exe'
[void][IO.Directory]::CreateDirectory($build)
& (Join-Path $tools 'icon.ps1') -OutputPath $icon
& $csc /nologo /target:winexe /platform:x64 /deterministic+ /optimize+ /codepage:65001 /reference:System.Windows.Forms.dll "/win32icon:$icon" "/out:$launcher" (Join-Path $tools 'Studio.cs')
if ($LASTEXITCODE) { throw 'Could not compile the Windows launcher.' }
$exporter = Join-Path $build 'MoonKara Export.exe'
& $csc /nologo /target:winexe /platform:x64 /deterministic+ /optimize+ /codepage:65001 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll "/win32icon:$icon" "/out:$exporter" (Join-Path $tools 'Export.cs')
if ($LASTEXITCODE) { throw 'Could not compile the export window.' }

# Collect notices for the installed SDK and only the optional data bundled
# into this specific HTML. Model files and raw dictionaries stay local.
$sdk = Join-Path $PSScriptRoot '.tools/moonbit'
if (-not (Test-Path -LiteralPath (Join-Path $sdk 'bin/moon.exe'))) {
    $sdk = Split-Path -Parent (Split-Path -Parent (Get-Command moon.exe).Source)
}
$html = [IO.File]::ReadAllText((Join-Path $dist 'MoonKara.html'))
$license = [IO.File]::ReadAllText((Join-Path $sdk 'lib/core/LICENSE'))
$credits = [IO.File]::ReadAllText((Join-Path $sdk 'CREDITS.md'))
$simd = $credits.IndexOf('- https://github.com/simdutf/simdutf', [StringComparison]::Ordinal)
$notices = @(
    'MiliKara | https://github.com/BilyHurington/MiliKara'
    [IO.File]::ReadAllText((Join-Path $tools 'MiliKara.LICENSE.txt'))
    'MoonBit core and runtime | Copyright 2025–2026 International Digital Economy Academy'
    $license
    if ($simd -ge 0) { $credits.Substring($simd) } else { $credits }
)
$ort = $html.IndexOf('<!-- ONNX Runtime Web', [StringComparison]::Ordinal)
if ($ort -ge 0) {
    $notices += $html.Substring($ort + 5, $html.IndexOf('-->', $ort) - $ort - 5)
}
$tag = '<script id="reading-license" type="text/plain">'
$start = $html.IndexOf($tag, [StringComparison]::Ordinal)
if ($start -lt 0) { throw 'Unrecognized MoonKara.html bundle.' }
$start += $tag.Length
$ipadic = $html.Substring($start, $html.IndexOf('</script>', $start) - $start)
if ($ipadic) { $notices += "MeCab IPADIC`n$ipadic" }
$noticeFile = Join-Path $build 'THIRD-PARTY.txt'
[IO.File]::WriteAllText($noticeFile, ($notices -join "`n`n"))

# Never enumerate dist or examples. Exclude local drafts, custom media and
# unrelated files even when a previous portable copy has been used to edit.
$files = [ordered]@{
    'MoonKara Studio.exe' = $launcher
    'MoonKara Export.exe' = $exporter
    'Start Here.txt' = Join-Path $tools 'Start Here.txt'
    'LICENSE' = Join-Path $PSScriptRoot 'LICENSE'
    'THIRD-PARTY.txt' = $noticeFile
    'app/MoonKara.html' = Join-Path $dist 'MoonKara.html'
    'cli/MoonKara.exe' = Join-Path $dist 'MoonKara.exe'
    'examples/hoshi.kara.lrc' = Join-Path $PSScriptRoot 'examples/hoshi.kara.lrc'
    'examples/hoshi.lrc' = Join-Path $PSScriptRoot 'examples/hoshi.lrc'
    'examples/hoshi.txt' = Join-Path $PSScriptRoot 'examples/hoshi.txt'
    'examples/hoshi-duet.moonkara.json' = Join-Path $PSScriptRoot 'examples/hoshi-duet.moonkara.json'
    'examples/ramune/ramune-stage.moonkara.json' = Join-Path $PSScriptRoot 'examples/ramune/ramune-stage.moonkara.json'
    'examples/ramune/ramune.mp3' = Join-Path $PSScriptRoot 'examples/ramune/ramune.mp3'
    'examples/ramune/CREDITS.txt' = Join-Path $PSScriptRoot 'examples/ramune/CREDITS.txt'
    'examples/ramune/NIT-SONG070-F001-COPYING.txt' = Join-Path $PSScriptRoot 'examples/ramune/NIT-SONG070-F001-COPYING.txt'
}
foreach ($item in $files.GetEnumerator()) {
    $target = Join-Path $folder $item.Key
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
    [IO.File]::Copy($item.Value, $target, $true)
}
$check = Start-Process -FilePath (Join-Path $folder 'MoonKara Studio.exe') -WindowStyle Hidden -ArgumentList '--check' -Wait -PassThru
if ($check.ExitCode) { throw 'The launcher could not locate the packaged HTML.' }
$exportCheck = Start-Process -FilePath (Join-Path $folder 'MoonKara Export.exe') -WindowStyle Hidden -ArgumentList '--check' -Wait -PassThru
if ($exportCheck.ExitCode) { throw 'The export window could not find the CLI.' }
& (Join-Path $folder 'cli/MoonKara.exe') --lang ja check (Join-Path $folder 'examples/hoshi.kara.lrc')
if ($LASTEXITCODE) { throw 'Japanese CLI smoke test failed.' }

# Stable order and timestamps make a repeat package from the same build
# byte-for-byte reproducible with the same packaging toolchain.
$archive = Join-Path $build "$name.zip"
$output = [IO.Compression.ZipArchive]::new([IO.File]::Create($archive), 'Create')
try {
    foreach ($item in $files.GetEnumerator()) {
        $entry = $output.CreateEntry("$name/$($item.Key)")
        $entry.LastWriteTime = [DateTimeOffset]'2000-01-01T00:00:00Z'
        $source = [IO.File]::OpenRead($item.Value)
        try {
            $destination = $entry.Open()
            try { $source.CopyTo($destination) } finally { $destination.Dispose() }
        } finally { $source.Dispose() }
    }
} finally { $output.Dispose() }
$inputZip = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    if ($inputZip.Entries.Count -ne $files.Count) { throw 'Unexpected ZIP contents.' }
    foreach ($key in $files.Keys) {
        $stream = $inputZip.GetEntry("$name/$key").Open()
        try { $hash = (Get-FileHash -InputStream $stream).Hash }
        finally { $stream.Dispose() }
        if ($hash -ne (Get-FileHash -LiteralPath (Join-Path $folder $key)).Hash) {
            throw "ZIP validation failed for $key."
        }
    }
} finally { $inputZip.Dispose() }
[IO.File]::Copy($archive, $zip, $true)
Write-Output "Packaged $zip"
Write-Output "SHA-256  $((Get-FileHash -LiteralPath $zip).Hash)"
