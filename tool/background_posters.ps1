# Run after flutter test integration_test/background_gallery_test.dart -d windows --dart-define=PRISM_POSTERS=true
# Only encodes the gallery renders. User artwork and video never enter the fixture.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$encoder = Join-Path $root 'windows\third_party\ffmpeg\ffmpeg.exe'
$source = Join-Path $root 'build\background-review\posters'
$out = Join-Path $root 'assets\backgrounds'
$frames = Get-ChildItem -LiteralPath $source -File -Filter '*.png'
if (!$frames) { throw 'Generate the gallery frames before running the encoder.' }
New-Item -ItemType Directory -Force -Path $out | Out-Null
foreach ($frame in $frames) {
    $target = Join-Path $out ($frame.BaseName + '.webp')
    & $encoder -nostdin -loglevel error -y -i $frame.FullName -frames:v 1 -c:v libwebp -quality 94 -compression_level 6 $target
    if ($LASTEXITCODE -ne 0) { throw "Encoding failed for $($frame.Name)" }
}
Get-ChildItem -LiteralPath $out -Filter '*.webp' | Measure-Object -Property Length -Sum
