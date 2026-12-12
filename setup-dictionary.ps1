#Requires -Version 7.0
# Run from any directory. Only the generated text and accompanying notice
# are consumed by the editor or CLI, never the CSV archive's build scripts.
$ErrorActionPreference = 'Stop'
$cache = Join-Path $PSScriptRoot '.tools\dictionary'
$archive = Join-Path $cache 'mecab-ipadic.tgz'
$url = 'https://deb.debian.org/debian/pool/main/m/mecab-ipadic/mecab-ipadic_2.7.0-20070801+main.orig.tar.gz'
$sourceHash = 'b62f527d881c504576baed9c6ef6561554658b175ce6ae0096a60307e49e3523'
$assets = @{
    'reading.lex' = '901717e2c5b5e88d08040074b598e518a399444ecf655804700d34a453c526e4'
    'COPYING' = '0cc49a2743d845a9f3ea44ec3d7a6acc0aa8f0380772020310f3389713c45cbc'
}

function Test-ReadingAsset($Path, $Expected) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Expected) {
        throw "SHA-256 mismatch. Move this file aside before retrying: $Path"
    }
    return $true
}

New-Item -ItemType Directory -Force -Path $cache | Out-Null
$missing = @($assets.Keys | Where-Object { -not (Test-ReadingAsset (Join-Path $cache $_) $assets[$_]) })
if ($missing.Count -gt 0) {
    $stage = New-Item -ItemType Directory -Path (Join-Path $cache ([IO.Path]::GetRandomFileName()))
    try {
        if (-not (Test-ReadingAsset $archive $sourceHash)) {
            $download = Join-Path $stage.FullName 'source.tar.gz'
            curl.exe --fail --silent --show-error --location --retry 3 --connect-timeout 20 --max-time 180 --proto '=https' -o $download $url
            if ($LASTEXITCODE -ne 0 -or -not (Test-ReadingAsset $download $sourceHash)) {
                throw "Dictionary download failed (curl $LASTEXITCODE)."
            }
            Move-Item -LiteralPath $download -Destination $archive
        }
        $source = 'mecab-ipadic-2.7.0-20070801'
        tar.exe -xzf $archive -C $stage.FullName "$source/COPYING" "$source/*.csv"
        if ($LASTEXITCODE -ne 0) { throw "Dictionary extraction failed (tar $LASTEXITCODE)." }
        node.exe (Join-Path $PSScriptRoot 'tools\dictionary\generate.mjs') (Join-Path $stage.FullName $source) $stage.FullName
        if ($LASTEXITCODE -ne 0) { throw 'Dictionary generation failed.' }
        foreach ($name in $assets.Keys) {
            if (-not (Test-ReadingAsset (Join-Path $stage.FullName $name) $assets[$name])) { throw "Missing $name" }
        }
        foreach ($name in $missing) {
            Move-Item -LiteralPath (Join-Path $stage.FullName $name) -Destination (Join-Path $cache $name)
        }
    } finally {
        $target = (Resolve-Path -LiteralPath $stage.FullName).Path
        if ((Split-Path -Parent $target) -eq (Resolve-Path -LiteralPath $cache).Path -and
            (Split-Path -Leaf $target) -eq $stage.Name -and
            -not ($stage.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Remove-Item -LiteralPath $target -Recurse -Force
        }
    }
}
Write-Host "Verified 121415 Japanese readings and IPADIC notice in $cache"
