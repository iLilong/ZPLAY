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
 Set-Content -LiteralPath (Join-Path $oldState 'watch_history.jsonl') -Value 'saved-history'
 $oldHash=(Get-FileHash (Join-Path $old 'mpv.conf')).Hash
 $setupLog=Join-Path $folder 'install.log'
 $params='/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /TASKS=migrate /LOG="'+$setupLog+'"'
 Run-Wait $Installer $params
 Assert (Test-Path (Join-Path $root 'ZPLAY.exe')) 'Player missing'
 Assert ((Get-FileHash (Join-Path $root 'ZPLAY.exe')).Hash -eq '4B89C8E6D4E4843BFC28518332D2501DE6BA4EFC5143F21D21919808D98F38CA') 'Installed binary differs from the verified build'
 Assert (Test-Path (Join-Path $cfg 'scripts\modernz.lua')) 'Approved interface missing'
 Assert ((Get-Content (Join-Path $cfg 'cinema_ui_overrides.conf')) -eq 'existing-settings') 'Existing settings changed'
 Assert ((Get-Content (Join-Path $cfg 'test-playlist.txt')) -eq 'my playlist') 'Playlist migration failed'
 Assert ((Get-Content (Join-Path $state 'watch_history.jsonl')) -eq 'saved-history') 'History migration failed'
 Assert ((Get-FileHash (Join-Path $old 'mpv.conf')).Hash -eq $oldHash) 'Old MPV modified'
 $key='HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths\ZPLAY.exe'
 Assert ((Get-Item -LiteralPath $key).GetValue('') -ieq (Join-Path $root 'ZPLAY.exe')) 'Native registration missing'
 $shortcut=Join-Path ([Environment]::GetFolderPath('Programs')) 'ZPLAY.lnk'
 Assert (Test-Path $shortcut) 'Start menu shortcut missing'
 Set-Content -LiteralPath (Join-Path $cfg 'mpv.conf') -Value 'my user-edited config'
 $repairLog=Join-Path $folder 'repair.log'
 Run-Wait $Installer ('/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /TASKS="" /LOG="'+$repairLog+'"')
 Assert ((Get-Content (Join-Path $cfg 'mpv.conf')) -eq 'my user-edited config') 'Repair overwrote user settings'
 $uninstaller=Get-ChildItem $root -Filter 'unins*.exe' | Select-Object -First 1
 Assert ($null -ne $uninstaller) 'Uninstaller missing'
 Run-Wait $uninstaller.FullName '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
 Assert (-not(Test-Path (Join-Path $root 'ZPLAY.exe'))) 'Uninstall failed to remove executable'
 Assert (Test-Path (Join-Path $cfg 'mpv.conf')) 'Uninstall removed configuration'
 Assert (Test-Path (Join-Path $state 'watch_history.jsonl')) 'Uninstall removed history'
 Assert ((Get-FileHash (Join-Path $old 'mpv.conf')).Hash -eq $oldHash) 'Uninstall changed original MPV'
 Assert (-not(Test-Path $key)) 'Uninstall did not remove the app registration'
 Set-Content -LiteralPath $result -Value 'PASS'
}catch {
 $_ | Out-String | Set-Content -LiteralPath $log
 Set-Content -LiteralPath $result -Value 'FAIL'
 exit 1
}
