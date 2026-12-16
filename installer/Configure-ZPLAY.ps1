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
    $original=[IO.File]::ReadAllText($target)
    $updated=$original
    $shipped=Join-Path $defaults $rel
    if((Test-Path -LiteralPath $shipped -PathType Leaf) -and ((Get-FileHash -LiteralPath $shipped).Hash -eq (Get-FileHash -LiteralPath $target).Hash)){continue}
    foreach($rule in @($rules | Where-Object {$_.path -eq $rel})){
      $from=$rule.from; $to=$rule.to
      if(-not $updated.Contains($from) -and $updated.Contains($from.Replace("`n","`r`n"))){$from=$from.Replace("`n","`r`n");$to=$to.Replace("`n","`r`n")}
      # Only upgrade an exact known default; keep all custom values and text.
      if(-not $updated.Contains($to) -and $updated.Contains($from)){
        $updated=$updated.Replace($from,$to)
      }
    }
    if($updated -cne $original){
      $backup=$target+'.pre-1.0.2-'+[Guid]::NewGuid().ToString('N')+'.bak'
      $tmp=$target+'.tmp-'+[Guid]::NewGuid().ToString('N')
      try{
        [IO.File]::WriteAllText($tmp,$updated,[Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($tmp,$target,$backup)
      }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
      Write-Log "Updated only recognised defaults in $target; backup $backup"
    }
  }
}

function Apply-CumulativeUI {
  $manifestPath=Join-Path $InstallDir 'tools\cumulative-ui-manifest.json'
  if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return}
  $manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
  $plan=@()
  foreach($entry in $manifest.files){
    $rel=[string]$entry.path
    if($rel -eq 'zplay.conf'){continue}
    if($rel -notmatch '^(scripts/[A-Za-z0-9_.-]+\.lua|script-opts/[A-Za-z0-9_.-]+\.(lua|ps1)|shaders/[A-Za-z0-9_.-]+\.glsl|input\.conf|menu\.conf)$'){throw "Unexpected UI manifest path: $rel"}
    $target=Join-Path $cfg $rel
    $source=Join-Path $defaults $rel
    if(!(Test-Path -LiteralPath $target -PathType Leaf)){Write-Log "UI update skipped: missing $rel";return}
    if(!(Test-Path -LiteralPath $source -PathType Leaf) -or (Get-FileHash -LiteralPath $source).Hash -ine $entry.sha256){throw "Bad shipped UI checksum: $rel"}
    $item=Get-Item -LiteralPath $target -Force
    if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){Write-Log "UI update skipped: linked $rel";return}
    $parent=Get-Item -LiteralPath $item.DirectoryName -Force
    if($parent.Attributes -band [IO.FileAttributes]::ReparsePoint){Write-Log "UI update skipped: linked parent $rel";return}
    $hash=(Get-FileHash -LiteralPath $target).Hash
    if($hash -ieq $entry.sha256){continue}
    $normalized=[IO.File]::ReadAllText($target).Replace("`r`n","`n")
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$normalHash=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($normalized)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
    if($entry.known_normalized_sha256 -notcontains $normalHash){Write-Log "UI update skipped: customized or unknown $rel; existing files retained.";return}
    $plan+=@{source=$source;target=$target;hash=$hash;relative=$rel}
  }
  $done=@()
  try{
    foreach($entry in $plan){
      if((Get-FileHash -LiteralPath $entry.target).Hash -ine $entry.hash){throw "Concurrent UI modification: $($entry.relative)"}
      $backup=$entry.target+'.pre-ui-1.0.9-'+[Guid]::NewGuid().ToString('N')+'.bak'
      $tmp=$entry.target+'.ui-tmp-'+[Guid]::NewGuid().ToString('N')
      try{
        [IO.File]::Copy($entry.source,$tmp,$false)
        [IO.File]::Replace($tmp,$entry.target,$backup)
        $done+=@{target=$entry.target;backup=$backup}
      }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
      Write-Log "Updated known UI file $($entry.relative); backup $backup"
    }
  }catch{
    foreach($entry in $done){[IO.File]::Copy($entry.backup,$entry.target,$true)}
    throw
  }
}

try {
  Write-Log 'Starting ZPLAY setup. Custom settings preserved; recognised defaults may be upgraded.'
  $exe=Join-Path $InstallDir 'ZPLAY.exe'
  $hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
  if($hash -ne (Get-Content -LiteralPath (Join-Path $InstallDir 'ZPLAY.sha256')).Trim()){throw 'ZPLAY executable checksum mismatch.'}
  $v=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
  if($v.ProductName -cne 'ZPLAY' -or $v.OriginalFilename -cne 'ZPLAY.exe' -or $v.ProductVersion -ne '1.0.2'){throw 'Incorrect ZPLAY executable metadata.'}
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
  Apply-CumulativeUI
  # Change only the newly installed/imported thumbnail configuration.
  if(-not $thumbExisting){
    $text=[IO.File]::ReadAllText($thumb)
    $text=[regex]::Replace($text,'(?im)^\s*mpv_path\s*=.*(?:\r?\n|$)','')
    [IO.File]::WriteAllText($thumb,$text.TrimEnd()+"`r`nmpv_path="+$exe+"`r`n",[Text.UTF8Encoding]::new($false))
  }
  Write-Log 'Native startup, SHA256 and non-overwriting configuration setup passed.'
  exit 0
}catch{Write-Log ("ERROR: "+$_.Exception.Message);exit 1}

