#Requires -Version 7.0
param([switch]$RuntimeOnly)
$ErrorActionPreference = 'Stop'
$cache = Join-Path $PSScriptRoot '.tools\acoustic'
$models = Join-Path $PSScriptRoot 'models'
$model = Join-Path $models 'kaiwa-kana-ctc.onnx'
$modelUrl = 'https://huggingface.co/shrippen/kaiwa-kana-ctc/resolve/99dd836ea672ee18abc88c7d6bb54fbbd187835b/model.int8.onnx?download=true'
$modelHash = 'a1f2bab0730eb63eaedcc24f79d23d976a64fdecf86b8cf0ccc5b10bf14126ee'
$size = 356148324
$archive = Join-Path $cache 'runtime.tgz'
$runtimeUrl = 'https://registry.npmjs.org/onnxruntime-web/-/onnxruntime-web-1.22.0.tgz'
$archiveHash = '51DFFE101A3A9A1B9A416B7F3A368E93488D5A35EA26879E305AFAC50104459748647D8E5A91B3BAE8F3EE57EE3818D46BA4C413FB1CE276FB0DAE5D34BDF87E'
$runtime = @{
    'package/dist/ort-wasm-simd-threaded.mjs' = '30DD851D9C00622940500F71DDD2FF8820C5CB65270816080175B958705385A8'
    'package/dist/ort.wasm.bundle.min.mjs' = 'E53392EA5F0E654ACF1866C16564B340661ED5D238F692C3C2BD40B940F924A2'
    'package/dist/ort-wasm-simd-threaded.wasm' = '71AEF04959C5C1B6DE461B6538E2058E306610034A85AAD2742D0C7FD4533FE4'
}
$options = '--fail', '--location', '--silent', '--show-error', '--retry', '4', '--retry-all-errors', '--connect-timeout', '20', '--max-time', '240', '--proto', '=https'

function Test-AcousticAsset($Path, $Digest, $Algorithm = 'SHA256') {
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    if ((Get-FileHash -LiteralPath $Path -Algorithm $Algorithm).Hash -ne $Digest) {
        throw "$Algorithm mismatch. Move this file aside before retrying: $Path"
    }
    return $true
}

New-Item -ItemType Directory -Force -Path $cache, $models | Out-Null
$missing = @($runtime.Keys | Where-Object { -not (Test-AcousticAsset (Join-Path $cache $_) $runtime[$_]) })
$hasArchive = Test-AcousticAsset $archive $archiveHash 'SHA512'
$hasModel = $RuntimeOnly -or (Test-AcousticAsset $model $modelHash)
if ($missing.Count -or -not $hasModel) {
    $chunk = Join-Path $cache ([IO.Path]::GetRandomFileName())
    $headers = "$chunk.headers"
    try {
        if ($missing.Count) {
            if (-not $hasArchive) {
                curl.exe @options --output $chunk $runtimeUrl
                if ($LASTEXITCODE -ne 0) { throw "ONNX Runtime download failed (curl $LASTEXITCODE)." }
                if (-not (Test-AcousticAsset $chunk $archiveHash 'SHA512')) { throw 'Missing runtime archive.' }
                Move-Item -LiteralPath $chunk -Destination $archive
            }
            tar.exe -xzf $archive -C $cache @missing
            if ($LASTEXITCODE -ne 0) { throw "ONNX Runtime extraction failed (tar $LASTEXITCODE)." }
            foreach ($name in $missing) {
                if (-not (Test-AcousticAsset (Join-Path $cache $name) $runtime[$name])) { throw "Missing $name" }
            }
        }
        if (-not $hasModel) {
            $part = Join-Path $cache 'kaiwa-kana-ctc.onnx.part'
            $first = if (Test-Path -LiteralPath $part) { (Get-Item -LiteralPath $part).Length } else { 0 }
            if ($first -gt $size) { throw "Oversized partial model. Move it aside before retrying: $part" }
            while ($first -lt $size) {
                $last = [Math]::Min([long]$size, $first + 8MB) - 1
                Write-Host "Model bytes $first-$last / $size"
                $expected = $last - $first + 1
                $status = curl.exe @options --range "$first-$last" --max-filesize $expected --dump-header $headers --write-out '%{http_code}' --output $chunk $modelUrl
                if ($LASTEXITCODE -ne 0 -or $status -ne '206' -or
                    (Get-Content -LiteralPath $headers) -notcontains "Content-Range: bytes $first-$last/$size" -or
                    (Get-Item -LiteralPath $chunk).Length -ne $expected) {
                    throw "Model range $first-$last failed (curl $LASTEXITCODE, HTTP $status). Run this script again to resume."
                }
                $bytes = [IO.File]::ReadAllBytes($chunk)
                $stream = [IO.File]::Open($part, 'Append', 'Write', 'None')
                try {
                    if ($stream.Length -ne $first) { throw "Partial file changed during download: $part" }
                    $stream.Write($bytes, 0, $bytes.Length)
                } finally { $stream.Dispose() }
                $first = $last + 1
            }
            if (-not (Test-AcousticAsset $part $modelHash)) { throw 'Missing model download.' }
            Move-Item -LiteralPath $part -Destination $model
        }
    } finally {
        Remove-Item -LiteralPath $chunk, $headers -Force -ErrorAction SilentlyContinue
    }
}
Write-Host "Verified ONNX Runtime Web 1.22.0"
if (-not $RuntimeOnly) { Write-Host "Verified $model" }
