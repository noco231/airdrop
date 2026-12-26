param([switch]$Ios)
Add-Type -AssemblyName System.Drawing
$b=[Drawing.Bitmap]::new(1024,1024)
$g=[Drawing.Graphics]::FromImage($b)
$g.SmoothingMode="AntiAlias"
$shape=[Drawing.Drawing2D.GraphicsPath]::new()
foreach($v in @(@(0,0,180),@(544,0,270),@(544,544,0),@(0,544,90))){$shape.AddArc($v[0],$v[1],480,480,$v[2],90)}
$shape.CloseFigure()
$brush=[Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.Rectangle]::new(0,0,1024,1024),[Drawing.Color]::FromArgb(16,217,236),[Drawing.Color]::FromArgb(83,22,222),65)
if ($Ios) { $g.FillRectangle($brush,0,0,1024,1024) }
else { $g.FillPath($brush,$shape) }
foreach($r in 165,265,365){
 $pen=[Drawing.Pen]::new([Drawing.Color]::FromArgb((335-$r/2),255,255,255),58)
 $pen.StartCap="Round"
 $pen.EndCap="Round"
 $g.DrawArc($pen,512-$r,490-$r,2*$r,2*$r,133,274)
}
$g.FillPolygon([Drawing.Brushes]::White,[Drawing.Point[]]@([Drawing.Point]::new(512,461),[Drawing.Point]::new(720,830),[Drawing.Point]::new(512,767),[Drawing.Point]::new(304,830)))
if ($Ios) {
 $assets = Join-Path $PSScriptRoot '..\ios\Runner\Assets.xcassets'
 foreach ($set in 'AppIcon.appiconset','LaunchImage.imageset') {
  $dir = Join-Path $assets $set
  $entries = (Get-Content -LiteralPath (Join-Path $dir 'Contents.json') -Raw | ConvertFrom-Json).images
  foreach ($entry in $entries) {
   $factor = [int]$entry.scale.TrimEnd('x')
   $launch = $set -eq 'LaunchImage.imageset'
   $size = if ($launch) {108 * $factor} else {[int]([double]$entry.size.Split('x')[0] * $factor)}
   $format = if ($launch) {[Drawing.Imaging.PixelFormat]::Format32bppArgb} else {[Drawing.Imaging.PixelFormat]::Format24bppRgb}
   $bitmap = [Drawing.Bitmap]::new($size,$size,$format)
   $ctx = [Drawing.Graphics]::FromImage($bitmap)
   $ctx.InterpolationMode = 'HighQualityBicubic'
   if ($launch) {
    $clip = $shape.Clone()
    $matrix = [Drawing.Drawing2D.Matrix]::new()
    $matrix.Scale(($size/1024),($size/1024))
    $clip.Transform($matrix)
    $ctx.SetClip($clip)
   }
   $ctx.DrawImage($b,0,0,$size,$size)
   $bitmap.Save((Join-Path $dir $entry.filename), [Drawing.Imaging.ImageFormat]::Png)
   $ctx.Dispose()
   $bitmap.Dispose()
  }
 }
 return
}
foreach($entry in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192;win=256;logo=512}.GetEnumerator()){
 $s=$entry.Value
 $bmp=[Drawing.Bitmap]::new($b,$s,$s)
 $m=[IO.MemoryStream]::new()
 $bmp.Save($m,[Drawing.Imaging.ImageFormat]::Png)
 if($s -eq 256){
 $w=[IO.BinaryWriter]::new([IO.File]::Create("$pwd\windows\runner\resources\app_icon.ico"))
 $w.Write([byte[]](0,0,1,0,1,0,0,0,0,0,1,0,32,0))
 $w.Write([int]$m.Length)
 $w.Write([int]22)
 $w.Write($m.ToArray())
 $w.Close()
 }elseif($s -eq 512){[IO.File]::WriteAllBytes("$pwd\logo.png",$m.ToArray())}
 else{[IO.File]::WriteAllBytes("$pwd\android\app\src\main\res\mipmap-$($entry.Key)\ic_launcher.png",$m.ToArray())}
}

