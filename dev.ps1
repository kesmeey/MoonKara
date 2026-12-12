param([switch]$Code)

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

if ($Code) {
    # A running VS Code process would otherwise reuse its previous SDK environment.
    $profileDir = Join-Path $PSScriptRoot '.tools\vscode-user'
    code --user-data-dir $profileDir --disable-extension moonbit.moonbit-lang-nightly --new-window $PSScriptRoot
}
