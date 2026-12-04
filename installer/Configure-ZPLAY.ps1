param([Parameter(Mandatory=$true)][string]$InstallDir,[switch]$Migrate)
$ErrorActionPreference='Stop'
$log=Join-Path $InstallDir 'ZPLAY-setup.log'
$cfg=Join-Path $env:APPDATA 'ZPLAY'
$old=Join-Path $env:APPDATA 'mpv'
$state=Join-Path $env:LOCALAPPDATA 'ZPLAY'
$oldState=Join-Path $env:LOCALAPPDATA 'mpv'
$defaults=Join-Path $InstallDir 'defaults'
function Write-Log([string]$message) {
  Add-Content -LiteralPath $log -Value "$(Get-Date -Format o) $message" -Encoding UTF8
}
function Safe-Directory([string]$path) {
  if(Test-Path -LiteralPath $path){
    $item=Get-Item -LiteralPath $path -Force
    if(-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Refusing to write through a non-directory or link: $path"}
  }else{New-Item -ItemType Directory -Path $path -Force | Out-Null}
}
function Copy-MissingFile([string]$from,[string]$to) {
  if(Test-Path -LiteralPath $to){return}
  $src=Get-Item -LiteralPath $from -Force
  if($src.Attributes -band [IO.FileAttributes]::ReparsePoint){return}
  Safe-Directory ([IO.Path]::GetDirectoryName($to))
  [IO.File]::Copy($from,$to,$false)
}
function Copy-MissingTree([string]$from,[string]$to) {
  if(-not(Test-Path -LiteralPath $from -PathType Container)){return}
  $src=Get-Item -LiteralPath $from -Force
  if($src.Attributes -band [IO.FileAttributes]::ReparsePoint){return}
  Safe-Directory $to
  foreach($child in (Get-ChildItem -LiteralPath $from -Force)){
    if($child.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
    $dest=Join-Path $to $child.Name
    if($child.PSIsContainer){Copy-MissingTree $child.FullName $dest}
    else{Copy-MissingFile $child.FullName $dest}
  }
}
try {
  Write-Log 'Starting ZPLAY setup. Existing files remain unchanged.'
  $exe=Join-Path $InstallDir 'ZPLAY.exe'
  $hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
  if($hash -ne (Get-Content -LiteralPath (Join-Path $InstallDir 'ZPLAY.sha256')).Trim()){throw 'ZPLAY executable checksum mismatch.'}
  $v=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
  if($v.ProductName -cne 'ZPLAY' -or $v.OriginalFilename -cne 'ZPLAY.exe' -or $v.ProductVersion -ne '1.0.0'){throw 'Incorrect ZPLAY executable metadata.'}
  $p=Start-Process -FilePath (Join-Path $InstallDir 'ZPLAY.com') -ArgumentList '--no-config --version' -WorkingDirectory $InstallDir -PassThru -WindowStyle Hidden
  if(-not $p.WaitForExit(30000)){$p.Kill();throw 'Native startup timed out.'}
  if($p.ExitCode -ne 0){throw "Native startup failed: $($p.ExitCode)"}
  Safe-Directory $cfg
  Safe-Directory $state
  $thumb=Join-Path $cfg 'script-opts\thumbfast.conf'
  $thumbExisting=Test-Path -LiteralPath $thumb
  # User-selected migration first recovers only prior override files.
  # Shipped defaults then take priority over old MPV's known script/config versions.
  if($Migrate -and (Test-Path -LiteralPath $old -PathType Container)){
    $source=Get-Item -LiteralPath $old -Force
    if($source.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Original MPV config is a link; use a manual migration.'}
    Safe-Directory (Join-Path $cfg 'script-opts')
    foreach($rel in @('cinema_ui_overrides.conf','script-opts\thumbfast.conf')){
      $from=Join-Path $old $rel
      if(Test-Path -LiteralPath $from -PathType Leaf){Copy-MissingFile $from (Join-Path $cfg $rel)}
    }
  }
  Copy-MissingTree $defaults $cfg
  if($Migrate -and (Test-Path -LiteralPath $old -PathType Container)){
    Copy-MissingTree $old $cfg
    if(Test-Path -LiteralPath $oldState -PathType Container){
      foreach($name in @('watch_later','watch_history.jsonl','command_history.txt')){
        $from=Join-Path $oldState $name
        $dest=Join-Path $state $name
        if(Test-Path -LiteralPath $from -PathType Container){Copy-MissingTree $from $dest}
        elseif(Test-Path -LiteralPath $from -PathType Leaf){Copy-MissingFile $from $dest}
      }
    }
  }
  # Change only the newly installed/imported thumbnail configuration.
  if(-not $thumbExisting){
    $text=[IO.File]::ReadAllText($thumb)
    $text=[regex]::Replace($text,'(?im)^\s*mpv_path\s*=.*(?:\r?\n|$)','')
    [IO.File]::WriteAllText($thumb,$text.TrimEnd()+"`r`nmpv_path="+$exe+"`r`n",[Text.UTF8Encoding]::new($false))
  }
  Write-Log 'Native startup, SHA256 and non-overwriting configuration setup passed.'
  exit 0
}catch{Write-Log ("ERROR: "+$_.Exception.Message);exit 1}
