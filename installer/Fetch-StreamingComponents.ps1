# Only fixed, official release assets are fetched at build time. ZPLAY setup
# itself stays fully offline and never installs any global PATH component.
param([Parameter(Mandatory=$true)][string]$OutputDir)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$OutputDir=(Resolve-Path -LiteralPath $OutputDir).Path
function Fetch-Pinned([string]$Url,[string]$Path,[string]$Sha256){
    Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing
    if((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Sha256){throw "SHA256 mismatch: $Path"}
}
$ytVersion='2026.12.06'
$denoVersion='v2.9.8'
$yt=Join-Path $OutputDir 'yt-dlp.exe'
$deno=Join-Path $OutputDir 'deno.exe'
$zip=Join-Path $env:RUNNER_TEMP 'zplay-deno-pinned.zip'
$stage=Join-Path $env:RUNNER_TEMP ('zplay-deno-'+[Guid]::NewGuid().ToString('N'))
Fetch-Pinned "https://github.com/yt-dlp/yt-dlp/releases/download/$ytVersion/yt-dlp.exe" $yt 'ac8abef21e2c2a6a341cff7969b05497aad40390b22beb5ab1bd1cdcf8792df5'
Fetch-Pinned "https://github.com/denoland/deno/releases/download/$denoVersion/deno-x86_64-pc-windows-msvc.zip" $zip 'cba84b26e0df5ae7f74fc66b86a95b866872a86292ebd84fa1e959927edd93bf'
Expand-Archive -LiteralPath $zip -DestinationPath $stage
Copy-Item -LiteralPath (Join-Path $stage 'deno.exe') -Destination $deno
Remove-Item -LiteralPath $stage -Recurse -Force
Remove-Item -LiteralPath $zip -Force
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/yt-dlp/yt-dlp/$ytVersion/THIRD_PARTY_LICENSES.txt" -OutFile (Join-Path $OutputDir 'yt-dlp-LICENSES.txt') -UseBasicParsing
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/denoland/deno/$denoVersion/LICENSE.md" -OutFile (Join-Path $OutputDir 'deno-LICENSE.md') -UseBasicParsing
$foundYt=(& $yt --ignore-config --version | Out-String).Trim()
if($LASTEXITCODE -ne 0 -or $foundYt -ne $ytVersion){throw "yt-dlp version mismatch: $foundYt"}
$foundDeno=(& $deno --version | Out-String).Trim()
if($LASTEXITCODE -ne 0 -or $foundDeno -notmatch 'deno 2\.9\.8\b'){throw "Deno version mismatch: $foundDeno"}
$extractors=(& $yt --ignore-config --list-extractors | Out-String)
if($LASTEXITCODE -ne 0 -or $extractors -notmatch '(?im)^youtube(?:\s|:|$)' -or $extractors -notmatch '(?im)^vk(?:\s|:|$)'){throw 'Required site extractors missing'}
$ytHash=(Get-FileHash -LiteralPath $yt -Algorithm SHA256).Hash
$denoHash=(Get-FileHash -LiteralPath $deno -Algorithm SHA256).Hash
@"
ZPLAY bundled streaming dependencies
yt-dlp $foundYt (SHA256 $ytHash)
Official binary and matching source:
https://github.com/yt-dlp/yt-dlp/releases/tag/$ytVersion
https://github.com/yt-dlp/yt-dlp/tree/$ytVersion
See yt-dlp-LICENSES.txt (including the bundled components' license terms).
Deno $denoVersion (SHA256 $denoHash)
Official binary and matching source:
https://github.com/denoland/deno/releases/tag/$denoVersion
https://github.com/denoland/deno/tree/$denoVersion
See deno-LICENSE.md. The separate upstream components retain their own licenses.
No original MPV executable or global PATH installation is required.
"@ | Set-Content -Encoding utf8 (Join-Path $OutputDir 'STREAMING_COMPONENTS.txt')
Write-Host 'PASS: pinned streaming components, executable versions, YouTube and VK extractors.'
