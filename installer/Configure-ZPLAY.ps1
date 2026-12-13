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
function Copy-MissingTree([string]$from,[string]$to,[switch]$SkipLegacyConfig) {
  if(-not(Test-Path -LiteralPath $from -PathType Container)){return}
  $src=Get-Item -LiteralPath $from -Force
  if($src.Attributes -band [IO.FileAttributes]::ReparsePoint){return}
  Safe-Directory $to
  foreach($child in (Get-ChildItem -LiteralPath $from -Force)){
    if($child.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
    if($SkipLegacyConfig -and $child.Name -ieq 'mpv.conf'){continue}
    $dest=Join-Path $to $child.Name
    if($child.PSIsContainer){Copy-MissingTree $child.FullName $dest}
    else{Copy-MissingFile $child.FullName $dest}
  }
}
function Migrate-ConfigName {
  $legacy=Join-Path $cfg 'mpv.conf'
  $new=Join-Path $cfg 'zplay.conf'
  if(-not(Test-Path -LiteralPath $legacy)){return}
  $item=Get-Item -LiteralPath $legacy -Force
  if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Legacy config is not an ordinary file; manual migration required.'}
  if(Test-Path -LiteralPath $new){
    $backup=Join-Path $cfg ('zplay.conf.legacy-'+[Guid]::NewGuid().ToString('N')+'.bak')
    [IO.File]::Move($legacy,$backup)
    Write-Log "Both names existed. Current zplay.conf retained, legacy config saved as $backup"
  }else{
    [IO.File]::Move($legacy,$new)
    Write-Log 'Migrated existing config to zplay.conf without resetting settings.'
  }
}
function Apply-KnownUpdates {
  $rules=Get-Content -LiteralPath (Join-Path $InstallDir 'tools\migration-rules.json') -Raw | ConvertFrom-Json
  foreach($rel in @($rules | ForEach-Object {$_.path} | Select-Object -Unique)){
    $target=Join-Path $cfg $rel
    if(-not(Test-Path -LiteralPath $target -PathType Leaf)){continue}
    $item=Get-Item -LiteralPath $target -Force
    if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
    $parent=Get-Item -LiteralPath $item.DirectoryName -Force
    if($parent.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
    $cm=Get-Content -LiteralPath (Join-Path $InstallDir 'tools\candidate-manifest.json') -Raw|ConvertFrom-Json
    $entry=@($cm.files|Where-Object {$_.path.Replace('/','\') -eq $rel.Replace('/','\')})|Select-Object -First 1
    if($entry){$hash=(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant();if($hash -eq $entry.sha256 -or $hash -eq $entry.preview_sha256){continue}}
    $original=[IO.File]::ReadAllText($target)
    $updated=$original
    foreach($rule in @($rules | Where-Object {$_.path -eq $rel})){
      $from=$rule.from; $to=$rule.to
      if(-not $updated.Contains($from) -and $updated.Contains($from.Replace("`n","`r`n"))){$from=$from.Replace("`n","`r`n");$to=$to.Replace("`n","`r`n")}
      # Only upgrade an exact known default; keep all custom values and text.
      if(-not $updated.Contains($to) -and $updated.Contains($from)){
        $updated=$updated.Replace($from,$to)
      }
    }
    if($updated -cne $original){
      $backup=$target+'.pre-1.0.3-'+[Guid]::NewGuid().ToString('N')+'.bak'
      $tmp=$target+'.tmp-'+[Guid]::NewGuid().ToString('N')
      try{
        [IO.File]::WriteAllText($tmp,$updated,[Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($tmp,$target,$backup)
      }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
      Write-Log "Updated only recognised defaults in $target; backup $backup"
    }
  }
}
function Candidate-Hash([string]$path) {
 $txt=[IO.File]::ReadAllText($path).Replace(([string][char]13+[char]10),([string][char]10))
 $sha=[Security.Cryptography.SHA256]::Create()
 try {return ([BitConverter]::ToString($sha.ComputeHash([Text.UTF8Encoding]::new($false).GetBytes($txt)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Write-CandidateFile([string]$target,[byte[]]$bytes){
 $tmp=$target+'.candidate-'+[Guid]::NewGuid().ToString('N')
 $backup=$target+'.pre-1.0.3-'+[Guid]::NewGuid().ToString('N')+'.bak'
 try{[IO.File]::WriteAllBytes($tmp,$bytes);[IO.File]::Replace($tmp,$target,$backup)}finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
 Write-Log "Updated $target; backup $backup"
}
function Apply-CandidateUpdates {
 $manifest=Get-Content -LiteralPath (Join-Path $InstallDir 'tools\candidate-manifest.json') -Raw|ConvertFrom-Json
 if($manifest.release -ne '1.0.3'){throw 'Invalid candidate manifest'}
 $plan=@()
 foreach($e in $manifest.files){
  if($e.path -notmatch '^(scripts/[A-Za-z0-9_.-]+\.lua|script-opts/[A-Za-z0-9_.-]+\.(lua|ps1)|input\.conf|menu\.conf) Custom settings preserved; recognised defaults may be upgraded.'
  $exe=Join-Path $InstallDir 'ZPLAY.exe'
  $hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
  if($hash -ne (Get-Content -LiteralPath (Join-Path $InstallDir 'ZPLAY.sha256')).Trim()){throw 'ZPLAY executable checksum mismatch.'}
  $v=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
  if($v.ProductName -cne 'ZPLAY' -or $v.OriginalFilename -cne 'ZPLAY.exe' -or $v.ProductVersion -ne '1.0.3'){throw 'Incorrect ZPLAY executable metadata.'}
  $p=Start-Process -FilePath (Join-Path $InstallDir 'ZPLAY.com') -ArgumentList '--no-config --version' -WorkingDirectory $InstallDir -PassThru -WindowStyle Hidden
  if(-not $p.WaitForExit(30000)){$p.Kill();throw 'Native startup timed out.'}
  if($p.ExitCode -ne 0){throw "Native startup failed: $($p.ExitCode)"}
  Safe-Directory $cfg
  Safe-Directory $state
  Migrate-ConfigName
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
  Copy-MissingTree $defaults $cfg -SkipLegacyConfig
  if($Migrate -and (Test-Path -LiteralPath $old -PathType Container)){
    Copy-MissingTree $old $cfg -SkipLegacyConfig
    if(Test-Path -LiteralPath $oldState -PathType Container){
      foreach($name in @('watch_later','watch_history.jsonl','command_history.txt')){
        $from=Join-Path $oldState $name
        $dest=Join-Path $state $name
        if(Test-Path -LiteralPath $from -PathType Container){Copy-MissingTree $from $dest}
        elseif(Test-Path -LiteralPath $from -PathType Leaf){Copy-MissingFile $from $dest}
      }
    }
  }
  Apply-KnownUpdates
  Apply-CandidateUpdates
  # Change only the newly installed/imported thumbnail configuration.
  if(-not $thumbExisting){
    $text=[IO.File]::ReadAllText($thumb)
    $text=[regex]::Replace($text,'(?im)^\s*mpv_path\s*=.*(?:\r?\n|$)','')
    [IO.File]::WriteAllText($thumb,$text.TrimEnd()+"`r`nmpv_path="+$exe+"`r`n",[Text.UTF8Encoding]::new($false))
  }
  Write-Log 'Native startup, SHA256 and non-overwriting configuration setup passed.'
  exit 0
}catch{Write-Log ("ERROR: "+$_.Exception.Message);exit 1}
){throw 'Invalid update path'}
  $rel=$e.path.Replace('/','\');$target=Join-Path $cfg $rel;$src=Join-Path $defaults $rel
  if((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -ne $e.sha256){throw "Candidate checksum mismatch: $rel"}
  Safe-Directory ([IO.Path]::GetDirectoryName($target))
  $item=Get-Item -LiteralPath $target -Force
  if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Refusing linked candidate file: $rel"}
  $hash=(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
  if($hash -eq $e.sha256){continue}
  $normal=Candidate-Hash $target
  if($normal -eq $e.normalized_sha256){continue}
  if($normal -ne $e.baseline_sha256_normalized -and $hash -ne $e.preview_sha256){throw "Customized script retained; manual migration required: $rel"}
  $plan+= [pscustomobject]@{Target=$target;Source=$src}
 }
 foreach($entry in $plan){Write-CandidateFile $entry.Target ([IO.File]::ReadAllBytes($entry.Source))}
 $marker=Join-Path $cfg 'zplay-1.0.3-migrated.txt'
 if(-not(Test-Path -LiteralPath $marker)){
  $target=Join-Path $cfg 'zplay.conf'
  $item=Get-Item -LiteralPath $target -Force
  if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked zplay.conf'}
  $text=[IO.File]::ReadAllText($target)
  $split=[regex]::Match($text,'(?m)^[ \t]*\[[^\]\r\n]+\]')
  if($split.Success){$main=$text.Substring(0,$split.Index);$tail=$text.Substring($split.Index)}else{$main=$text;$tail=''}
  $style=[ordered]@{'osd-font'='"Montserrat Thin"';'osd-font-size'='32';'osd-bold'='no';'osd-border-size'='0';'osd-shadow-offset'='0';'sub-font'='"Montserrat Thin"';'sub-font-size'='32';'sub-scale-by-window'='no';'sub-scale'='1';'sub-bold'='no';'sub-border-size'='0.35';'sub-shadow-offset'='0';'sub-color'='"#FFF5EFDB"';'sub-ass-override'='strip';'secondary-sub-ass-override'='strip'}
  foreach($k in $style.Keys){$main=[regex]::Replace($main,('(?im)^[ \t]*'+[regex]::Escape($k)+'[ \t]*=.*(?:\r?\n|$)'),'')}
  $nl=[Environment]::NewLine
  $main=([regex]::Replace($main,'(?m)^# ZPLAY 1\.0\.3(?: preview -)? unified typography\s* Custom settings preserved; recognised defaults may be upgraded.'
  $exe=Join-Path $InstallDir 'ZPLAY.exe'
  $hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
  if($hash -ne (Get-Content -LiteralPath (Join-Path $InstallDir 'ZPLAY.sha256')).Trim()){throw 'ZPLAY executable checksum mismatch.'}
  $v=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
  if($v.ProductName -cne 'ZPLAY' -or $v.OriginalFilename -cne 'ZPLAY.exe' -or $v.ProductVersion -ne '1.0.3'){throw 'Incorrect ZPLAY executable metadata.'}
  $p=Start-Process -FilePath (Join-Path $InstallDir 'ZPLAY.com') -ArgumentList '--no-config --version' -WorkingDirectory $InstallDir -PassThru -WindowStyle Hidden
  if(-not $p.WaitForExit(30000)){$p.Kill();throw 'Native startup timed out.'}
  if($p.ExitCode -ne 0){throw "Native startup failed: $($p.ExitCode)"}
  Safe-Directory $cfg
  Safe-Directory $state
  Migrate-ConfigName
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
  Copy-MissingTree $defaults $cfg -SkipLegacyConfig
  if($Migrate -and (Test-Path -LiteralPath $old -PathType Container)){
    Copy-MissingTree $old $cfg -SkipLegacyConfig
    if(Test-Path -LiteralPath $oldState -PathType Container){
      foreach($name in @('watch_later','watch_history.jsonl','command_history.txt')){
        $from=Join-Path $oldState $name
        $dest=Join-Path $state $name
        if(Test-Path -LiteralPath $from -PathType Container){Copy-MissingTree $from $dest}
        elseif(Test-Path -LiteralPath $from -PathType Leaf){Copy-MissingFile $from $dest}
      }
    }
  }
  Apply-KnownUpdates
  # Change only the newly installed/imported thumbnail configuration.
  if(-not $thumbExisting){
    $text=[IO.File]::ReadAllText($thumb)
    $text=[regex]::Replace($text,'(?im)^\s*mpv_path\s*=.*(?:\r?\n|$)','')
    [IO.File]::WriteAllText($thumb,$text.TrimEnd()+"`r`nmpv_path="+$exe+"`r`n",[Text.UTF8Encoding]::new($false))
  }
  Write-Log 'Native startup, SHA256 and non-overwriting configuration setup passed.'
  exit 0
}catch{Write-Log ("ERROR: "+$_.Exception.Message);exit 1}
,'')).TrimEnd()+$nl+$nl+'# ZPLAY 1.0.3 unified typography'+$nl
  foreach($k in $style.Keys){$main+=$k+'='+$style[$k]+$nl}
  Write-CandidateFile $target ([Text.UTF8Encoding]::new($false).GetBytes($main+$nl+$tail))
  [IO.File]::WriteAllText($marker,'1.0.3')
 }
}
try {
  Write-Log 'Starting ZPLAY setup. Custom settings preserved; recognised defaults may be upgraded.'
  $exe=Join-Path $InstallDir 'ZPLAY.exe'
  $hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
  if($hash -ne (Get-Content -LiteralPath (Join-Path $InstallDir 'ZPLAY.sha256')).Trim()){throw 'ZPLAY executable checksum mismatch.'}
  $v=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
  if($v.ProductName -cne 'ZPLAY' -or $v.OriginalFilename -cne 'ZPLAY.exe' -or $v.ProductVersion -ne '1.0.3'){throw 'Incorrect ZPLAY executable metadata.'}
  $p=Start-Process -FilePath (Join-Path $InstallDir 'ZPLAY.com') -ArgumentList '--no-config --version' -WorkingDirectory $InstallDir -PassThru -WindowStyle Hidden
  if(-not $p.WaitForExit(30000)){$p.Kill();throw 'Native startup timed out.'}
  if($p.ExitCode -ne 0){throw "Native startup failed: $($p.ExitCode)"}
  Safe-Directory $cfg
  Safe-Directory $state
  Migrate-ConfigName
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
  Copy-MissingTree $defaults $cfg -SkipLegacyConfig
  if($Migrate -and (Test-Path -LiteralPath $old -PathType Container)){
    Copy-MissingTree $old $cfg -SkipLegacyConfig
    if(Test-Path -LiteralPath $oldState -PathType Container){
      foreach($name in @('watch_later','watch_history.jsonl','command_history.txt')){
        $from=Join-Path $oldState $name
        $dest=Join-Path $state $name
        if(Test-Path -LiteralPath $from -PathType Container){Copy-MissingTree $from $dest}
        elseif(Test-Path -LiteralPath $from -PathType Leaf){Copy-MissingFile $from $dest}
      }
    }
  }
  Apply-KnownUpdates
  # Change only the newly installed/imported thumbnail configuration.
  if(-not $thumbExisting){
    $text=[IO.File]::ReadAllText($thumb)
    $text=[regex]::Replace($text,'(?im)^\s*mpv_path\s*=.*(?:\r?\n|$)','')
    [IO.File]::WriteAllText($thumb,$text.TrimEnd()+"`r`nmpv_path="+$exe+"`r`n",[Text.UTF8Encoding]::new($false))
  }
  Write-Log 'Native startup, SHA256 and non-overwriting configuration setup passed.'
  exit 0
}catch{Write-Log ("ERROR: "+$_.Exception.Message);exit 1}
