param([string]$InitialDirectory = '', [ValidateSet('open','append','folder','library-music','library-video','library-photos','saved-add')][string]$Mode='open')
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Application]::EnableVisualStyles()
if ($Mode -eq 'folder' -or $Mode -like 'library-*') {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = if ($Mode -like 'library-*') { 'Choose Library Folder' } else { 'Open Media Folder' }
    if ($InitialDirectory -and (Test-Path -LiteralPath $InitialDirectory -PathType Container)) { $dlg.SelectedPath=$InitialDirectory }
    try {
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            Write-Output ('MPV_MEDIA:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($dlg.SelectedPath)))
        }
    } finally { $dlg.Dispose() }
    exit
}
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = 'Open Media - ZPLAY'
$dlg.Filter = 'Media|*.mp4;*.mkv;*.mov;*.avi;*.wmv;*.webm;*.m4v;*.ts;*.m2ts;*.flv;*.mp3;*.flac;*.m4a;*.wav;*.ogg;*.opus;*.aac;*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif|All Files|*.*'
$dlg.Multiselect = $true
$dlg.CheckFileExists = $true
if ($InitialDirectory -and (Test-Path -LiteralPath $InitialDirectory -PathType Container)) {
    $dlg.InitialDirectory = $InitialDirectory
}
try {
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        foreach ($file in $dlg.FileNames) {
          $bytes = [System.Text.Encoding]::UTF8.GetBytes($file)
          Write-Output ('MPV_MEDIA:' + [Convert]::ToBase64String($bytes))
        }
    }
} finally {
    $dlg.Dispose()
}
