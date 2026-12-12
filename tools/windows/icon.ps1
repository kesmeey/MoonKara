# Draw the editor's crescent and waveform as a PNG-backed Windows icon.
param([Parameter(Mandatory)][string]$OutputPath)
Add-Type -AssemblyName System.Drawing
$image = [Drawing.Bitmap]::new(256, 256)
$g = [Drawing.Graphics]::FromImage($image)
$ink = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#171622'))
$moon = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#B8A3FF'))
$wave = [Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml('#FFE08B'), 14)
$png = [IO.MemoryStream]::new()
try {
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.FillEllipse($ink, 0, 0, 256, 256)
    $g.FillEllipse($moon, 35, 35, 186, 186)
    $g.FillEllipse($ink, 82, 24, 160, 160)
    $wave.StartCap = $wave.EndCap = [Drawing.Drawing2D.LineCap]::Round
    $x = 116
    foreach ($height in 14, 30, 44, 23, 10) {
        $g.DrawLine($wave, $x, (114 - $height), $x, (114 + $height))
        $x += 23
    }
    $image.Save($png, [Drawing.Imaging.ImageFormat]::Png)
    # ICONDIR, one 256x256 ICONDIRENTRY, then its data at byte offset 22.
    $bytes = [byte[]](0,0,1,0,1,0, 0,0,0,0,1,0,32,0) +
        [BitConverter]::GetBytes([int]$png.Length) + [byte[]](22,0,0,0) + $png.ToArray()
    [IO.File]::WriteAllBytes($OutputPath, $bytes)
} finally {
    $png.Dispose()
    $wave.Dispose()
    $moon.Dispose()
    $ink.Dispose()
    $g.Dispose()
    $image.Dispose()
}
