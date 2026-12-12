param([switch]$Code, [switch]$Build)

$sdk = Join-Path $PSScriptRoot '.tools\moonbit'
$bin = Join-Path $sdk 'bin'
if (Test-Path -LiteralPath (Join-Path $bin 'moon.exe')) {
    $env:MOON_TOOLCHAIN_ROOT = $sdk
    $env:MOON_HOME = $sdk
    if (($env:Path -split ';')[0] -ne $bin) {
        $env:Path = "$bin;$env:Path"
    }
}

if (-not (Get-Command moon.exe -ErrorAction SilentlyContinue)) {
    throw 'Install the MoonBit SDK from https://www.moonbitlang.com/download/ first.'
}
moon.exe version --all
if ($LASTEXITCODE -ne 0) { throw 'Could not load the MoonBit SDK.' }

$lexicon = Join-Path $PSScriptRoot '.tools\dictionary\reading.lex'
if (-not $env:MOONKARA_LEXICON -and (Test-Path -LiteralPath $lexicon -PathType Leaf)) {
    $env:MOONKARA_LEXICON = $lexicon
}

$ffmpegConfig = Join-Path $PSScriptRoot '.tools\ffmpeg.path'
if (-not $env:MOONKARA_FFMPEG -and (Test-Path -LiteralPath $ffmpegConfig -PathType Leaf)) {
    $configuredFFmpeg = ([string](Get-Content -LiteralPath $ffmpegConfig -Encoding UTF8 -Raw)).Trim()
    if ($configuredFFmpeg -and (Test-Path -LiteralPath $configuredFFmpeg -PathType Leaf)) {
        $env:MOONKARA_FFMPEG = $configuredFFmpeg
    }
}

if ($Build) {
    Push-Location -LiteralPath $PSScriptRoot
    try {
        moon.exe build cmd/main --release --target native --deny-warn
        if ($LASTEXITCODE -ne 0) { throw 'Native build failed.' }
        if (-not (Get-Command node.exe -ErrorAction SilentlyContinue)) {
            throw 'Node.js is required to bundle the offline editor.'
        }
        node.exe studio/build.mjs
        if ($LASTEXITCODE -ne 0) { throw 'Studio build failed.' }
        $dist = New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot 'dist') -Force -ErrorAction Stop
        Copy-Item -LiteralPath '_build\native\release\build\cmd\main\main.exe' -Destination (Join-Path $dist.FullName 'MoonKara.exe') -ErrorAction Stop
        Copy-Item -LiteralPath '_build\MoonKara.html' -Destination $dist.FullName -ErrorAction Stop
        Write-Output "Built MoonKara.exe and MoonKara.html in $($dist.FullName)"
    } finally {
        Pop-Location
    }
}

if ($Code) {
    # A running VS Code process would otherwise reuse its previous SDK environment.
    $profileDir = Join-Path $PSScriptRoot '.tools\vscode-user'
    code --user-data-dir $profileDir --disable-extension moonbit.moonbit-lang-nightly --new-window $PSScriptRoot
}
