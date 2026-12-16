param(
 [Parameter(Mandatory=$true)][string]$MediaPath,
 [Parameter(Mandatory=$true)][string]$OutputPath,
 [Parameter(Mandatory=$true)][int]$Width,
 [Parameter(Mandatory=$true)][int]$Height
)
$ErrorActionPreference='Stop'
if ($Width -lt 1 -or $Height -lt 1 -or $Width -gt 1200 -or $Height -gt 800) { exit 2 }
if (-not (Test-Path -LiteralPath $MediaPath -PathType Leaf)) { exit 2 }
$ff=Join-Path $env:LOCALAPPDATA 'Programs\ZPLAY\ffmpeg.exe'
if(-not (Test-Path -LiteralPath $ff -PathType Leaf)){Write-Error 'Bundled FFmpeg not found. Repair ZPLAY 1.0.3 installation.';exit 3}
$filter="scale=${Width}:${Height}:force_original_aspect_ratio=decrease,pad=${Width}:${Height}:(ow-iw)/2:(oh-ih)/2"
$expected=[long]$Width*$Height*4
$stage=$OutputPath+'.'+[Guid]::NewGuid().ToString('N')+'.partial'
try{
 # Prefer a representative video frame; short clips and photos fall back to frame zero.
 $seeks=if([IO.Path]::GetExtension($MediaPath) -match '^\.(jpg|jpeg|png|bmp|gif|webp|tiff?)$'){@('0')}else{@('3','0')}
 foreach($seek in $seeks){
  Remove-Item -LiteralPath $stage -Force -ErrorAction SilentlyContinue
  & $ff -nostdin -v error -y -ss $seek -i $MediaPath -map '0:V:0' -frames:v 1 -vf $filter -pix_fmt bgra -threads 1 -f rawvideo $stage
  if($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $stage -PathType Leaf) -and (Get-Item -LiteralPath $stage).Length -eq $expected){
   Move-Item -LiteralPath $stage -Destination $OutputPath -Force
   exit 0
  }
 }
 exit 1
}finally{Remove-Item -LiteralPath $stage -Force -ErrorAction SilentlyContinue}
