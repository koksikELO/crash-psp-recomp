# Creates a "Crash PSP Recomp" desktop shortcut with the crate icon.
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Crash PSP Recomp.lnk'))
$s.TargetPath = Join-Path $Here 'Launch.bat'; $s.WorkingDirectory = $Here
$s.IconLocation = (Join-Path $Here 'crash.ico'); $s.Save()
Write-Host 'Desktop shortcut created.'
