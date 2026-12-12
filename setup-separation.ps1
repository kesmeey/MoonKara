#Requires -Version 7.0
# Install the two fixed Spleeter models. ONNX Runtime is provided by setup-acoustic.ps1.
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'setup-acoustic.ps1') -RuntimeOnly
$folder = Join-Path $PSScriptRoot 'models\spleeter'
$revision = '7001ba316a615cacddb3f9ef3ec416661a277e26'
$base = "https://huggingface.co/csukuangfj/sherpa-onnx-spleeter-2stems/resolve/$revision"
$files = @(
    @{ Name = 'vocals.onnx'; Size = 39318336; Hash = 'bdc16ab6bf6117ddd4842c19e80e40e2be188fc555295064d424616b0224ac97' },
    @{ Name = 'accompaniment.onnx'; Size = 39318343; Hash = '671ace17acd3720674a2bc14de32ac6292453dec20d9eb0ba4255d4ad8e3d8c0' }
)
New-Item -ItemType Directory -Force -Path $folder | Out-Null
foreach ($item in $files) {
    $path = Join-Path $folder $item.Name
    if (Test-Path -LiteralPath $path) {
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $item.Hash) {
            throw "SHA-256 mismatch. Move the existing file aside: $path"
        }
        Write-Host "Verified $path"
        continue
    }
    $temp = Join-Path $folder ([IO.Path]::GetRandomFileName())
    $fragment = "$temp.part"
    try {
        for ($offset = 0; $offset -lt $item.Size; $offset += 8MB) {
            $end = [Math]::Min($offset + 8MB, $item.Size) - 1
            Write-Host "Downloading $($item.Name) bytes $offset-$end"
            $status = curl.exe --fail --location --silent --show-error --proto '=https' --retry 3 --connect-timeout 15 --max-time 100 --range "$offset-$end" --output $fragment --write-out '%{http_code}' "$base/$($item.Name)?download=true"
            if ($LASTEXITCODE -or $status -ne '206' -or (Get-Item -LiteralPath $fragment).Length -ne $end - $offset + 1) {
                throw "Could not fetch $($item.Name) bytes $offset-$end, HTTP $status."
            }
            $stream = [IO.File]::Open($temp, 'Append', 'Write', 'None')
            try { $stream.Write([IO.File]::ReadAllBytes($fragment)) } finally { $stream.Dispose() }
        }
        if ((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash -ne $item.Hash) {
            throw "SHA-256 mismatch: $($item.Name)"
        }
        Move-Item -LiteralPath $temp -Destination $path
        Write-Host "Verified $path"
    } finally {
        Remove-Item -LiteralPath $fragment,$temp -Force -ErrorAction SilentlyContinue
    }
}
