param([Parameter(Mandatory=$true)][string]$OutputDir)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$out=(Resolve-Path -LiteralPath $OutputDir).Path
$stage=Join-Path $env:RUNNER_TEMP ('zplay-extra-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage|Out-Null
function Fetch([string]$url,[string]$name,[string]$hash){
 $zip=Join-Path $stage ($name+'.zip')
 Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip
 if((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $hash){throw "Checksum mismatch for $name"}
 $dir=Join-Path $stage $name;Expand-Archive -LiteralPath $zip -DestinationPath $dir
 return $dir
}
try{
 $ff=Fetch 'https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-essentials_build.zip' 'ffmpeg' 'b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd'
 $rc=Fetch 'https://github.com/rclone/rclone/releases/download/v1.76.1/rclone-v1.76.1-windows-amd64.zip' 'rclone' 'dd427474e0cdb8bf1461c742340c893f153ec7bede92e5c1c80659248ec1dfa8'
 foreach($name in @('ffmpeg.exe','ffprobe.exe')){
  $file=Get-ChildItem -LiteralPath $ff -Recurse -File -Filter $name|Select-Object -First 1
  if(-not $file){throw "Missing $name"}
  Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $out $name)
 }
 $r=Get-ChildItem -LiteralPath $rc -Recurse -File -Filter rclone.exe|Select-Object -First 1
 if(-not $r){throw 'Missing rclone.exe'};Copy-Item -LiteralPath $r.FullName -Destination (Join-Path $out 'rclone.exe')
 $lic=Get-ChildItem -LiteralPath $ff -Recurse -File | Where-Object {$_.Name -match '^LICENSE(\.txt)?$'} | Select-Object -First 1
 if(-not $lic){throw 'FFmpeg license not found'}
 Copy-Item -LiteralPath $lic.FullName -Destination (Join-Path $out 'FFmpeg-LICENSE.txt')
 Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/rclone/rclone/v1.76.1/COPYING' -OutFile (Join-Path $out 'rclone-LICENSE.txt')
 $ffv=(& (Join-Path $out 'ffmpeg.exe') -version | Out-String)
 if($LASTEXITCODE -ne 0 -or $ffv -notmatch 'ffmpeg version 9\.1'){throw 'Unexpected FFmpeg version'}
 $rv=(& (Join-Path $out 'rclone.exe') version | Out-String)
 if($LASTEXITCODE -ne 0 -or $rv -notmatch 'rclone v1\.76\.1'){throw 'Unexpected rclone version'}
 @"
FFmpeg 9.1 Gyan essentials Windows x64
https://github.com/GyanD/codexffmpeg/releases/tag/9.1
Source: https://github.com/FFmpeg/FFmpeg/tree/n9.1
Archive SHA256 b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd
$ffv
rclone v1.76.1
https://github.com/rclone/rclone/releases/tag/v1.76.1
Source: https://github.com/rclone/rclone/tree/v1.76.1
Archive SHA256 dd427474e0cdb8bf1461c742340c893f153ec7bede92e5c1c80659248ec1dfa8
$rv
"@|Set-Content -Encoding utf8 (Join-Path $out 'EXTRA_COMPONENTS.txt')
 Write-Host 'Pinned FFmpeg and rclone archive checksums and versions passed.'
}finally{Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
