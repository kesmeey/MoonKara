#Requires -Version 7.0
# Optional NextFire MMS karaoke model. The source and the local ONNX
# conversion are licensed CC BY-NC-SA 4.0. Do not use commercially.
$ErrorActionPreference = 'Stop'
$revision = '2ab2b5f46539ee284703c281f286b01d2410ee12'
$uri = "https://huggingface.co/NextFire/mms-300m-ForcedAligner-karaoke-ja-Latn/resolve/$revision/model.safetensors?download=true"
$size = 1261938632
$sha = '4d1d6fbb543534ab32bcceac5f5a42052c7fde3d16a83cbbce858473d5735042'
$cache = (New-Item -ItemType Directory -Force -Path (Join-Path $PSScriptRoot '.tools/singing')).FullName
$source = Join-Path $cache 'model.safetensors'
$output = Join-Path $PSScriptRoot 'models/nextfire-ja.onnx'
$outputHash = '1bc01b3c557af45da902b2e064370aa1d668f1909c3cb35b12fa13bbe49fd32a'
& (Join-Path $PSScriptRoot 'setup-acoustic.ps1') -RuntimeOnly
if (Test-Path -LiteralPath $output) {
    if ((Get-FileHash -LiteralPath $output).Hash -ne $outputHash) { throw "Unexpected model at $output. Move it aside first." }
    Write-Host "Verified $output (NextFire, CC BY-NC-SA 4.0)"
    return
}
if (!(Get-Command node.exe -ErrorAction SilentlyContinue)) { throw 'Install Node.js before converting the model.' }

if (!(Test-Path -LiteralPath $source)) {
    Write-Host 'Downloading Japanese karaoke weights (1.26 GB, CC BY-NC-SA 4.0).'
    $chunk = 8MB
    $count = [int][Math]::Ceiling($size / $chunk)
    0..($count - 1) | ForEach-Object -Parallel {
        $file = Join-Path $using:cache "part-$_.bin"
        $a = $_ * $using:chunk
        $b = [Math]::Min([int]($a + $using:chunk), [int]$using:size) - 1
        if ((Test-Path -LiteralPath $file) -and (Get-Item -LiteralPath $file).Length -eq $b - $a + 1) { return }
        $status = curl.exe --fail --silent --location --proto '=https' --connect-timeout 15 --max-time 90 --retry 5 --retry-all-errors --range "$a-$b" --output "$file.partial" --write-out '%{http_code}' $using:uri
        if ($LASTEXITCODE -or $status -ne '206' -or (Get-Item -LiteralPath "$file.partial").Length -ne $b - $a + 1) {
            throw "Failed to fetch model range $a-$b. Re-run to resume."
        }
        Move-Item -LiteralPath "$file.partial" -Destination $file -Force
    } -ThrottleLimit 5
    $out = [IO.File]::Create("$source.partial")
    try {
        for ($i = 0; $i -lt $count; $i++) {
            $part = [IO.File]::OpenRead((Join-Path $cache "part-$i.bin"))
            try { $part.CopyTo($out) } finally { $part.Dispose() }
        }
    } finally { $out.Dispose() }
    if ((Get-FileHash -LiteralPath "$source.partial").Hash -ne $sha) {
        throw 'The checkpoint failed SHA-256 validation. Check the range cache in .tools/singing.'
    }
    Move-Item -LiteralPath "$source.partial" -Destination $source
    for ($i = 0; $i -lt $count; $i++) {
        Remove-Item -LiteralPath (Join-Path $cache "part-$i.bin")
    }
}
Write-Host 'Converting the pinned checkpoint to quantized ONNX locally.'
$part = Join-Path $cache 'nextfire-ja.onnx.partial'
node.exe (Join-Path $PSScriptRoot 'tools/pack-singing.mjs') $source $part
if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath $part).Hash -ne $outputHash) {
    throw 'The ONNX model failed validation. Check the original checkpoint and Node.js installation.'
}
Move-Item -LiteralPath $part -Destination $output
Write-Host "Verified $output (NextFire, CC BY-NC-SA 4.0)"
