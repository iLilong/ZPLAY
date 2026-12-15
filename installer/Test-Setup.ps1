param([Parameter(Mandatory=$true)][string]$Installer)
$ErrorActionPreference='Stop'
$folder=Split-Path -Parent $Installer
$result=Join-Path $folder 'result.txt'
$log=Join-Path $folder 'test.log'
function Assert($value,[string]$message){if(-not $value){throw $message}}
function Run-Wait([string]$path,[string]$arguments){
 Add-Content -LiteralPath (Join-Path $folder "started.log") -Value ("RUN: "+$path)
 $p=Start-Process -FilePath $path -ArgumentList $arguments -PassThru -Wait
 Add-Content -LiteralPath (Join-Path $folder "started.log") -Value ("EXIT: "+$p.ExitCode)
 Assert ($p.ExitCode -eq 0) "Process failed: $path ($($p.ExitCode))"
}
try {
 Set-Content -LiteralPath (Join-Path $folder 'started.log') -Value 'Standard-user test launched'
 $principal=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
 Assert (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) 'Installer test must be a standard user'
 $root=Join-Path $env:LOCALAPPDATA 'Programs\ZPLAY'
 $cfg=Join-Path $env:APPDATA 'ZPLAY'
 $old=Join-Path $env:APPDATA 'mpv'
 $state=Join-Path $env:LOCALAPPDATA 'ZPLAY'
 $oldState=Join-Path $env:LOCALAPPDATA 'mpv'
 New-Item -ItemType Directory -Force -Path $old,$oldState,$cfg | Out-Null
 Set-Content -LiteralPath (Join-Path $old 'mpv.conf') -Value 'original-do-not-edit'
 Set-Content -LiteralPath (Join-Path $old 'test-playlist.txt') -Value 'my playlist'
 Set-Content -LiteralPath (Join-Path $cfg 'cinema_ui_overrides.conf') -Value 'existing-settings'
 $legacy=@'
# --- DEFAULT: MAXIMUM LOW PICTURE QUALITY / MINIMUM GPU RENDERING LOAD ---
# Fast hardware filtering for all video scaling; no optional picture effects.
scale=bilinear
cscale=bilinear
dscale=bilinear
volume=37
'@
 Set-Content -LiteralPath (Join-Path $cfg 'mpv.conf') -Value $legacy -Encoding UTF8
 $legacyHash=(Get-FileHash (Join-Path $cfg 'mpv.conf')).Hash
 Set-Content -LiteralPath (Join-Path $oldState 'watch_history.jsonl') -Value 'saved-history'
 $oldHash=(Get-FileHash (Join-Path $old 'mpv.conf')).Hash
 $setupLog=Join-Path $folder 'install.log'
 $params='/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /TASKS=migrate /LOG="'+$setupLog+'"'
 Run-Wait $Installer $params
 Assert (Test-Path (Join-Path $root 'ZPLAY.exe')) 'Player missing'
 Assert (([Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $root 'ZPLAY.exe'))).ProductVersion -eq '1.0.8') 'Incorrect native version'
 Assert (Test-Path (Join-Path $cfg 'fonts\Montserrat-ExtraLight.ttf')) 'Subtitle font missing'
 $manifest=Get-Content -LiteralPath (Join-Path $root 'tools\candidate-manifest.json') -Raw|ConvertFrom-Json
 foreach($e in $manifest.files){Assert ((Get-FileHash (Join-Path $cfg $e.path)).Hash -eq $e.sha256) ('Wrong installed payload: '+$e.path)}
 Assert ((Get-FileHash (Join-Path $root 'ZPLAY.exe')).Hash -eq (Get-Content -LiteralPath (Join-Path $folder 'expected-native.sha256')).Trim()) 'Installed binary differs from the verified build'
 Assert (Test-Path (Join-Path $cfg 'scripts\modernz.lua')) 'Approved interface missing'
 Assert (Test-Path (Join-Path $cfg 'scripts\action_detail.lua')) 'Action Detail control missing'
 Assert (Test-Path (Join-Path $cfg 'scripts\online_video.lua')) 'Online video control missing'
 Assert (Test-Path (Join-Path $root 'yt-dlp.exe')) 'Streaming resolver missing'
 Assert (Test-Path (Join-Path $root 'deno.exe')) 'JavaScript runtime missing'
 Assert ((Get-Content -LiteralPath (Join-Path $cfg 'input.conf') -Raw) -match 'online_video open') 'Online video shortcut missing'
 Assert ((Get-Content -LiteralPath (Join-Path $cfg 'scripts\media_library.lua') -Raw) -match 'Online Video') 'Home link missing'
 Assert ((Get-Content -LiteralPath (Join-Path $cfg 'scripts\cinema_menu.lua') -Raw) -match 'zplay_panels') 'Unified controls missing'
 foreach($name in @('ffmpeg.exe','ffprobe.exe','rclone.exe')){Assert (Test-Path (Join-Path $root $name)) "Missing component: $name"}
 foreach($name in @('zplay_panels.lua','zplay_mode.lua','zplay_services.lua','zplay_storage.lua')){Assert (Test-Path (Join-Path $cfg ('scripts\'+$name))) "Missing candidate script: $name"}
 Assert (Test-Path (Join-Path $cfg 'shaders\ActionDetail.glsl')) 'Action Detail shader missing'
 Assert (-not(Test-Path (Join-Path $cfg 'mpv.conf'))) 'Former config name remains active'
 $current=Join-Path $cfg 'zplay.conf'
 Assert (Test-Path $current) 'Native configuration missing'
 $content=Get-Content -LiteralPath $current -Raw
 Assert ($content -match '(?m)^volume=37\s*$') 'Custom setting was lost'
 foreach($p in @($manifest.subtitle.PSObject.Properties)+@($manifest.window.PSObject.Properties)){Assert ($content.Contains($p.Name+'='+$p.Value)) ('Wrong config default: '+$p.Name)}
 Assert ($content -match '(?m)^scale=spline36\s*$' -and $content -match '(?m)^dscale=mitchell\s*$') 'Known scaling defaults were not upgraded'
 $backup=Get-ChildItem $cfg -Filter 'zplay.conf.pre-1.0.3-*.bak' | Where-Object {(Get-FileHash $_.FullName).Hash -eq $legacyHash} | Select-Object -First 1
 Assert ($null -ne $backup -and (Get-FileHash $backup.FullName).Hash -eq $legacyHash) 'Original config not preserved byte-for-byte'
 Assert ((Get-Content -LiteralPath (Join-Path $cfg 'menu.conf') -Raw) -match 'Config Editor') 'Config editor label not migrated'
 Assert ((Get-Content -LiteralPath (Join-Path $cfg 'scripts\cinema_menu.lua') -Raw) -match 'Action Detail') 'Action Detail engine access missing' 
 Assert ((Get-Content (Join-Path $cfg 'cinema_ui_overrides.conf')) -eq 'existing-settings') 'Existing settings changed'
 Assert ((Get-Content (Join-Path $cfg 'test-playlist.txt')) -eq 'my playlist') 'Playlist migration failed'
 Assert ((Get-Content (Join-Path $state 'watch_history.jsonl')) -eq 'saved-history') 'History migration failed'
 Assert ((Get-FileHash (Join-Path $old 'mpv.conf')).Hash -eq $oldHash) 'Old MPV modified'
 $key='HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths\ZPLAY.exe'
 Assert ((Get-Item -LiteralPath $key).GetValue('') -ieq (Join-Path $root 'ZPLAY.exe')) 'Native registration missing'
 $shortcut=Join-Path ([Environment]::GetFolderPath('Programs')) 'ZPLAY.lnk'
 Assert (Test-Path $shortcut) 'Start menu shortcut missing'
 $queue=Join-Path $cfg 'zplay-download-queue.json'
 Set-Content -LiteralPath $queue -Value '[{"title":"existing download","status":"Paused"}]'
 $queueHash=(Get-FileHash $queue).Hash
 $prior=Join-Path $folder 'prior107'
 if(Test-Path $prior){foreach($e in $manifest.files){$p=Join-Path $prior $e.path;if(Test-Path $p){Copy-Item -LiteralPath $p -Destination (Join-Path $cfg $e.path) -Force}}}
 Set-Content -LiteralPath (Join-Path $cfg 'zplay.conf') -Value 'my user-edited config'
 Set-Content -LiteralPath (Join-Path $cfg 'mpv.conf') -Value 'legacy collision backup'
 $repairLog=Join-Path $folder 'repair.log'
 Run-Wait $Installer ('/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /TASKS="" /LOG="'+$repairLog+'"')
 Assert ((Get-Content (Join-Path $cfg 'zplay.conf')) -eq 'my user-edited config') 'Repair overwrote user settings'
 foreach($e in $manifest.files){Assert ((Get-FileHash (Join-Path $cfg $e.path)).Hash -eq $e.sha256) ('Upgrade did not restore current payload: '+$e.path)}
 Assert ((Get-FileHash $queue).Hash -eq $queueHash) 'Download queue overwritten'
 $collision=Get-ChildItem $cfg -Filter 'zplay.conf.legacy-*.bak' | Select-Object -First 1
 Assert ($null -ne $collision -and (Get-Content $collision.FullName) -eq 'legacy collision backup') 'Collision backup failed'
 $uninstaller=Get-ChildItem $root -Filter 'unins*.exe' | Select-Object -First 1
 Assert ($null -ne $uninstaller) 'Uninstaller missing'
 Run-Wait $uninstaller.FullName '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
 Assert (-not(Test-Path (Join-Path $root 'ZPLAY.exe'))) 'Uninstall failed to remove executable'
 Assert (-not(Test-Path (Join-Path $root 'yt-dlp.exe'))) 'Uninstall failed to remove streaming resolver'
 Assert (-not(Test-Path (Join-Path $root 'deno.exe'))) 'Uninstall failed to remove JavaScript runtime'
 foreach($name in @('ffmpeg.exe','ffprobe.exe','rclone.exe')){Assert (-not(Test-Path (Join-Path $root $name))) "Uninstall failed to remove $name"}
 Assert (Test-Path (Join-Path $cfg 'zplay.conf')) 'Uninstall removed configuration'
 Assert (Test-Path (Join-Path $state 'watch_history.jsonl')) 'Uninstall removed history'
 Assert ((Get-FileHash (Join-Path $old 'mpv.conf')).Hash -eq $oldHash) 'Uninstall changed original MPV'
 Assert (-not(Test-Path $key)) 'Uninstall did not remove the app registration'
 Set-Content -LiteralPath $result -Value 'PASS'
}catch {
 $_ | Out-String | Set-Content -LiteralPath $log
 Set-Content -LiteralPath $result -Value 'FAIL'
 exit 1
}
