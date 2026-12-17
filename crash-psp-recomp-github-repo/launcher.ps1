# Crash PSP Recomp Launcher  -  front end for the psprecomp pipeline.
# Games: Crash of the Titans, Crash: Mind over Mutant (PSP).
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Continue'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$CfgPath = Join-Path $Here 'launcher.json'

$Cfg = [ordered]@{
  GamesDir   = (Join-Path $env:USERPROFILE 'Documents')
  Toolkit    = (Join-Path $Here 'psprecomp')
  Work       = (Join-Path $Here 'work')
  Scale      = 2
  Renderer   = 'software'
  MaxFrames  = 0
  Upscale    = 'nearest'
  AA         = 'none'
  Discord    = $true
  DiscordAppId = ''
  IconSource = ''
  DumpDir    = (Join-Path $env:USERPROFILE 'Documents\PPSSPP\PSP\SYSTEM\DUMP')
}
if (Test-Path $CfgPath) {
  try { (Get-Content $CfgPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $Cfg[$_.Name] = $_.Value } } catch {}
}
function Save-Cfg { $Cfg | ConvertTo-Json | Set-Content $CfgPath -Encoding UTF8 }

$Bg=[Drawing.Color]::FromArgb(12,16,44); $Panel=[Drawing.Color]::FromArgb(22,32,76); $Orange=[Drawing.Color]::FromArgb(255,138,0)
$Wood=[Drawing.Color]::FromArgb(36,62,142); $Aku=[Drawing.Color]::FromArgb(60,200,120)
$script:EnvExtra=@{}
$Tools = Join-Path $Here 'tools'
$ToolDefs = @(
  @{ Name='CMake';     Url='https://github.com/Kitware/CMake/releases/download/v3.30.5/cmake-3.30.5-windows-x86_64.zip'; Dest=$Tools; Bin='cmake-3.30.5-windows-x86_64\bin'; Probe='cmake.exe' },
  @{ Name='Ninja';     Url='https://github.com/ninja-build/ninja/releases/download/v1.12.1/ninja-win.zip'; Dest=(Join-Path $Tools 'ninja'); Bin='ninja'; Probe='ninja.exe' },
  @{ Name='Compiler';  Url='https://github.com/mstorsjo/llvm-mingw/releases/download/20241030/llvm-mingw-20241030-ucrt-x86_64.zip'; Dest=$Tools; Bin='llvm-mingw-20241030-ucrt-x86_64\bin'; Probe='clang.exe' }
)
$Games = @(
  @{ Id='titans'; Name='Crash of the Titans';      Rx='titan';  Title='Crash of the Titans (PSP)' },
  @{ Id='mutant'; Name='Crash: Mind over Mutant';  Rx='mutant'; Title='Crash: Mind over Mutant (PSP)' }
)

# ---------- UI ----------
$form = New-Object Windows.Forms.Form
$form.Text = 'Crash PSP Recomp Launcher'; $form.Size = '900,845'; $form.StartPosition = 'CenterScreen'
$form.BackColor = $Bg; $form.ForeColor = [Drawing.Color]::White
$form.Font = New-Object Drawing.Font('Segoe UI',9.5)
$ico=Join-Path $Here 'crash.ico'; if (Test-Path $ico) { $form.Icon = New-Object Drawing.Icon($ico) }

function New-Label($t,$x,$y,$w=400,$h=22){ $l=New-Object Windows.Forms.Label; $l.Text=$t; $l.Location="$x,$y"; $l.Size="$w,$h"; $l.ForeColor=[Drawing.Color]::Gainsboro; $form.Controls.Add($l); $l }
function New-Btn($t,$x,$y,$w,$h=30){ $b=New-Object Windows.Forms.Button; $b.Text=$t; $b.Location="$x,$y"; $b.Size="$w,$h"; $b.FlatStyle='Flat'; $b.BackColor=$Wood; $b.ForeColor=[Drawing.Color]::White; $b.FlatAppearance.BorderColor=$Orange; $form.Controls.Add($b); $b }

$null = New-Label 'CRASH PSP RECOMP  -  WOAH!' 16 10 600 34
$form.Controls[0].Font = New-Object Drawing.Font('Segoe UI Black',17); $form.Controls[0].ForeColor=$Orange
$null = New-Label 'Games folder:' 16 50 90
$txtDir = New-Object Windows.Forms.TextBox; $txtDir.Location='110,47'; $txtDir.Size='650,24'; $txtDir.Text=$Cfg.GamesDir; $form.Controls.Add($txtDir)
$btnBrowse = New-Btn 'Browse' 770 45 100 28

$log = New-Object Windows.Forms.TextBox
$log.Multiline=$true; $log.ScrollBars='Vertical'; $log.ReadOnly=$true; $log.Location='16,520'; $log.Size='855,265'
$log.BackColor=[Drawing.Color]::FromArgb(14,15,19); $log.ForeColor=[Drawing.Color]::FromArgb(120,255,170); $log.Font=New-Object Drawing.Font('Consolas',9)
$form.Controls.Add($log)
function Log($m){ $log.AppendText("$m`r`n"); [Windows.Forms.Application]::DoEvents() }

$panels = @{}
$y = 90
foreach ($g in $Games) {
  $gb = New-Object Windows.Forms.GroupBox; $gb.Text=$g.Name; $gb.Location="16,$y"; $gb.Size='855,115'; $gb.ForeColor=$Orange; $gb.BackColor=$Panel; $form.Controls.Add($gb)
  $st = New-Object Windows.Forms.Label; $st.Location='12,24'; $st.Size='830,38'; $st.ForeColor=[Drawing.Color]::Gainsboro; $gb.Controls.Add($st)
  $x = 12
  $btns = @{}
  foreach ($s in @('1 Toolkit','2 Inspect','3 Extract data','4 Emit C','5 Build','Play')) {
    $b = New-Object Windows.Forms.Button; $b.Text=$s; $b.Location="$x,68"; $b.Size='125,32'; $b.FlatStyle='Flat'
    $b.BackColor=$Wood; $b.FlatAppearance.BorderColor=$Orange; $b.ForeColor=[Drawing.Color]::White; $b.Tag=@{G=$g;S=$s}
    if ($s -eq 'Play') { $b.BackColor=$Orange; $b.ForeColor=[Drawing.Color]::Black; $b.Font=New-Object Drawing.Font('Segoe UI Black',10) }
    $gb.Controls.Add($b); $btns[$s]=$b; $x += 135
  }
  $panels[$g.Id] = @{ Status=$st; Btns=$btns }
  $y += 125
}
$btnAll = New-Btn 'Open work folder' 16 295 150 28
$btnKeys = New-Btn 'Open README' 176 295 130 28
function Import-Eboot($g) {
  $d = New-Object Windows.Forms.OpenFileDialog
  $d.Title = "Pick the decrypted EBOOT for $($g.Name)"
  if (Test-Path $Cfg.DumpDir) { $d.InitialDirectory = $Cfg.DumpDir }
  if ($d.ShowDialog() -ne 'OK') { return }
  $b = [IO.File]::ReadAllBytes($d.FileName)[0..3]
  if (-not ($b[0] -eq 0x7F -and $b[1] -eq 0x45)) { Log "$($d.FileName) is not a decrypted ELF (no 7F 45 4C 46 header). Skipped."; return }
  Copy-Item $d.FileName (Join-Path (GameDir $g) 'module.elf') -Force
  Log "Imported $($d.FileName) as work\$($g.Id)\module.elf"; Refresh-Status
}
$btnImpT = New-Btn 'Import Titans EBOOT' 316 295 170 28
$btnImpM = New-Btn 'Import Mutant EBOOT' 496 295 170 28
$btnImpT.Add_Click({ Import-Eboot $Games[0] })
$btnImpM.Add_Click({ Import-Eboot $Games[1] })

# ---------- graphics / settings ----------
$gs = New-Object Windows.Forms.GroupBox; $gs.Text='Graphics && game settings'; $gs.Location='16,335'; $gs.Size='855,170'; $gs.ForeColor=$Orange; $gs.BackColor=$Panel; $form.Controls.Add($gs)
function SLbl($t,$x,$y){ $l=New-Object Windows.Forms.Label; $l.Text=$t; $l.Location="$x,$y"; $l.Size='120,20'; $l.ForeColor=[Drawing.Color]::Gainsboro; $gs.Controls.Add($l) }
function SCombo($x,$y,$items,$sel){ $c=New-Object Windows.Forms.ComboBox; $c.DropDownStyle='DropDownList'; $c.Location="$x,$y"; $c.Size='125,24'; $items|%{[void]$c.Items.Add($_)}; $c.SelectedItem=$sel; $c.BackColor=$Bg; $c.ForeColor=[Drawing.Color]::White; $gs.Controls.Add($c); $c }
$ResOpts=[ordered]@{ '480x272 (1x)'=1; '960x544 (2x)'=2; '1440x816 (3x)'=3; '1920x1088 (4x)'=4; 'Fit screen'=0 }
$selRes = $ResOpts.Keys | Where-Object { $ResOpts[$_] -eq [int]$Cfg.Scale } | Select-Object -First 1
if (-not $selRes) { $selRes = '960x544 (2x)' }
SLbl 'Resolution' 12 28; $cbScale = SCombo 80 25 @($ResOpts.Keys) $selRes
SLbl 'Renderer' 270 28; $cbRend = SCombo 340 25 @('software') ([string]$Cfg.Renderer)
SLbl 'Frame cap (0=off)' 470 28; $nuCap = New-Object Windows.Forms.NumericUpDown; $nuCap.Location='590,25'; $nuCap.Size='70,24'; $nuCap.Maximum=1000000; $nuCap.Value=[int]$Cfg.MaxFrames; $gs.Controls.Add($nuCap)
$UpMap=[ordered]@{'Nearest'='nearest';'Bilinear'='bilinear';'FSR-style'='fsr'}
$AAMap=[ordered]@{'Off'='none';'FXAA'='fxaa';'SMAA-style'='smaa'}
$selUp = $UpMap.Keys | Where-Object { $UpMap[$_] -eq $Cfg.Upscale } | Select-Object -First 1; if (-not $selUp) { $selUp='Nearest' }
$selAA = $AAMap.Keys | Where-Object { $AAMap[$_] -eq $Cfg.AA } | Select-Object -First 1; if (-not $selAA) { $selAA='Off' }
SLbl 'Upscaler' 12 61; $cbUp = SCombo 80 58 @($UpMap.Keys) $selUp
SLbl 'Anti-aliasing' 270 61; $cbAA = SCombo 360 58 @($AAMap.Keys) $selAA
$cbDisc = New-Object Windows.Forms.CheckBox; $cbDisc.Text='Discord Rich Presence'; $cbDisc.Location='505,59'; $cbDisc.Size='190,24'; $cbDisc.ForeColor=[Drawing.Color]::Gainsboro; $cbDisc.Checked=[bool]$Cfg.Discord; $gs.Controls.Add($cbDisc)
$btnDid = New-Object Windows.Forms.Button; $btnDid.Text='Discord setup...'; $btnDid.Location='705,57'; $btnDid.Size='135,28'; $btnDid.FlatStyle='Flat'; $btnDid.BackColor=$Wood; $btnDid.ForeColor=[Drawing.Color]::White; $btnDid.FlatAppearance.BorderColor=$Orange; $gs.Controls.Add($btnDid)
$btnDid.Add_Click({ Show-DiscordSetup })
$lblNote = New-Object Windows.Forms.Label; $lblNote.Location='12,127'; $lblNote.Size='830,30'; $lblNote.ForeColor=[Drawing.Color]::Silver
$lblNote.Text='Filters run on the CPU on the 480x272 frame of the software renderer, so they are lookalike versions (not the original FSR/FXAA/SMAA shaders) and work best at 2x or bigger. Fullscreen/vsync need toolkit support first.'
$gs.Controls.Add($lblNote)
$btnShort = New-Btn 'Make desktop shortcut' 676 295 190 28
$btnShort.Add_Click({ & (Join-Path $Here 'Create-Shortcut.ps1') | Out-Null; Log 'Desktop shortcut created (crate icon).' })

# ---------- cheats (CWCheat format), icon, controls ----------
function Cheat-Path($g){ Join-Path (GameDir $g) 'cheats.ini' }
function Read-Cheats($path){
  $list=@(); $cur=$null
  foreach($ln in (Get-Content -LiteralPath $path -ErrorAction SilentlyContinue)){
    $t=$ln.Trim()
    if($t -match '^_C([01])\s*(.*)$'){ $cur=@{Name=$Matches[2];On=($Matches[1] -eq '1');Lines=(New-Object Collections.ArrayList)}; $list+=,$cur }
    elseif($cur -and $t -match '^_L\s+(0x[0-9A-Fa-f]{8})\s+(0x[0-9A-Fa-f]{8})'){ [void]$cur.Lines.Add("$($Matches[1]) $($Matches[2])") }
  }
  ,$list
}
function Save-Cheats($g,$list){
  $o=@(); foreach($c in $list){ $o+=("_C"+$(if($c.On){'1'}else{'0'})+" "+$c.Name); foreach($l in $c.Lines){ $o+="_L $l" } }
  Set-Content -LiteralPath (Cheat-Path $g) $o -Encoding ASCII
  $a=@(); foreach($c in $list){ if($c.On){ foreach($l in $c.Lines){ $a+=$l } } }
  Set-Content -LiteralPath (Join-Path (GameDir $g) 'cheats_active.txt') $a -Encoding ASCII
}
function Show-Cheats($g){
  $p=Cheat-Path $g
  if(-not (Test-Path -LiteralPath $p)){
    $id=$null; $idf=Join-Path (GameDir $g) 'discid.txt'; if(Test-Path $idf){ $id=(Get-Content $idf -Raw).Trim() }
    $ppc=$null
    if($id){ $cand=Join-Path (Split-Path (Split-Path $Cfg.DumpDir)) "Cheats\$id.ini"; if(Test-Path -LiteralPath $cand){ $ppc=$cand } }
    if($ppc){ Copy-Item -LiteralPath $ppc $p; Log "Imported PPSSPP cheat file: $ppc" }
    else {
      Set-Content -LiteralPath $p @('# CWCheat format. Paste your codes below, e.g.:','_C0 Example cheat','_L 0x20123456 0x00000009') -Encoding ASCII
      Log "Created $p - paste CWCheat codes into it, save, then open Cheats again."; Start-Process notepad.exe $p; return
    }
  }
  $list=Read-Cheats $p
  if($list.Count -eq 0){ Log "No cheats found in $p"; Start-Process notepad.exe $p; return }
  $f=New-Object Windows.Forms.Form; $f.Text="Cheats - $($g.Name)"; $f.Size='460,520'; $f.StartPosition='CenterParent'; $f.BackColor=$Bg; $f.ForeColor=[Drawing.Color]::White
  $clb=New-Object Windows.Forms.CheckedListBox; $clb.Location='12,12'; $clb.Size='420,400'; $clb.BackColor=$Panel; $clb.ForeColor=[Drawing.Color]::White; $clb.CheckOnClick=$true; $f.Controls.Add($clb)
  for($i=0;$i -lt $list.Count;$i++){ [void]$clb.Items.Add($list[$i].Name,$list[$i].On) }
  $ok=New-Object Windows.Forms.Button; $ok.Text='Save'; $ok.Location='12,425'; $ok.Size='100,32'; $ok.FlatStyle='Flat'; $ok.BackColor=$Orange; $ok.ForeColor=[Drawing.Color]::Black; $f.Controls.Add($ok)
  $ed=New-Object Windows.Forms.Button; $ed.Text='Edit file'; $ed.Location='122,425'; $ed.Size='100,32'; $ed.FlatStyle='Flat'; $ed.BackColor=$Wood; $f.Controls.Add($ed)
  $ok.Add_Click({ for($i=0;$i -lt $list.Count;$i++){ $list[$i].On=$clb.GetItemChecked($i) }; Save-Cheats $g $list; Log "Cheats saved for $($g.Name): $(@($list|Where-Object{$_.On}).Count) enabled. They apply on next Play."; $f.Close() }.GetNewClosure())
  $ed.Add_Click({ Start-Process notepad.exe $p }.GetNewClosure())
  [void]$f.ShowDialog()
}
function Convert-ToIco($src,$dst){
  $img=[Drawing.Image]::FromFile($src); $sizes=@(16,32,48,64,128,256); $pngs=@()
  foreach($sz in $sizes){
    $bmp=New-Object Drawing.Bitmap($sz,$sz,[Drawing.Imaging.PixelFormat]::Format32bppArgb); $gr=[Drawing.Graphics]::FromImage($bmp)
    $gr.InterpolationMode='HighQualityBicubic'; $gr.DrawImage($img,0,0,$sz,$sz); $gr.Dispose()
    $m=New-Object IO.MemoryStream; $bmp.Save($m,[Drawing.Imaging.ImageFormat]::Png); $pngs+=,$m.ToArray(); $bmp.Dispose()
  }
  $img.Dispose()
  $ms=New-Object IO.MemoryStream; $bw=New-Object IO.BinaryWriter($ms)
  $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$sizes.Count)
  $off=6+16*$sizes.Count
  for($i=0;$i -lt $sizes.Count;$i++){
    $d=$sizes[$i]; if($d -ge 256){ $d=0 }
    $bw.Write([byte]$d); $bw.Write([byte]$d); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$pngs[$i].Length); $bw.Write([uint32]$off); $off+=$pngs[$i].Length
  }
  foreach($pg in $pngs){ $bw.Write([byte[]]$pg) }
  $bw.Flush(); [IO.File]::WriteAllBytes($dst,$ms.ToArray())
}
$btnChT = New-Btn 'Titans cheats' 12 91 130 28;  $gs.Controls.Add($btnChT)
$btnChM = New-Btn 'Mutant cheats' 152 91 130 28; $gs.Controls.Add($btnChM)
$btnCtl = New-Btn 'Keyboard controls' 292 91 150 28; $gs.Controls.Add($btnCtl)
$btnIco = New-Btn 'Set icon from image' 452 91 170 28; $gs.Controls.Add($btnIco)
foreach($b in @($btnChT,$btnChM,$btnCtl,$btnIco)){ $b.BackColor=$Wood; $b.FlatAppearance.BorderColor=$Orange }
$btnChT.Add_Click({ Show-Cheats $Games[0] })
$btnChM.Add_Click({ Show-Cheats $Games[1] })
$btnCtl.Add_Click({ [void][Windows.Forms.MessageBox]::Show("Keyboard`r`n  Arrows = D-pad`r`n  Z = Cross   X = Circle`r`n  A = Square  S = Triangle`r`n  Q / W = L / R`r`n  Enter = Start`r`n  Backspace = Select`r`n`r`nXbox controller works too: d-pad, left stick, A/B/X/Y = Cross/Circle/Square/Triangle, bumpers/triggers = L/R, Start, Back.`r`n`r`n(These bindings are built into psprecomp's window layer.)","Controls") })
$btnIco.Add_Click({
  $d=New-Object Windows.Forms.OpenFileDialog; $d.Title='Pick a square image (PNG/JPG) of your own for the icon'; $d.Filter='Images|*.png;*.jpg;*.jpeg;*.bmp'
  if($d.ShowDialog() -ne 'OK'){ return }
  try {
    Convert-ToIco $d.FileName (Join-Path $Here 'crash.ico'); $Cfg.IconSource=$d.FileName; Save-Cfg
    Copy-Item (Join-Path $Here 'crash.ico') (Join-Path $Here 'host\crash.ico') -Force
    $form.Icon = New-Object Drawing.Icon((Join-Path $Here 'crash.ico'))
    Log 'Icon updated. Rebuild (stage 5) for game.exe and click "Make desktop shortcut" to refresh the shortcut.'
  } catch { Log "Icon conversion failed: $($_.Exception.Message)" }
})

# ---------- Discord Rich Presence (local IPC pipe, no SDK) ----------
$script:DiscPipe=$null; $script:DiscStatus=''
function Discord-Send($op,$obj){
  $b=[Text.Encoding]::UTF8.GetBytes(($obj | ConvertTo-Json -Depth 8 -Compress)); $h=New-Object byte[] 8
  [BitConverter]::GetBytes([int32]$op).CopyTo($h,0); [BitConverter]::GetBytes([int32]$b.Length).CopyTo($h,4)
  $script:DiscPipe.Write($h,0,8); $script:DiscPipe.Write($b,0,$b.Length); $script:DiscPipe.Flush()
}
function Discord-Read {
  $buf=New-Object byte[] 4096; $t=$script:DiscPipe.ReadAsync($buf,0,4096)
  if (-not $t.Wait(2000)) { return '' }
  if ($t.Result -le 8) { return '' }
  [Text.Encoding]::UTF8.GetString($buf,8,$t.Result-8)
}
function Discord-Stop { if ($script:DiscPipe) { try { $script:DiscPipe.Dispose() } catch {}; $script:DiscPipe=$null } }
function Discord-Fail($msg) { $script:DiscStatus=$msg; Log $msg; Discord-Stop; $false }
function Discord-Start($details,$state,$force=$false){
  if (-not $force -and -not $cbDisc.Checked) { return $false }
  if (-not $Cfg.DiscordAppId) { return (Discord-Fail 'Discord: no Application ID yet - use Discord setup.') }
  try {
    Discord-Stop
    for ($i=0; $i -lt 10 -and -not $script:DiscPipe; $i++) {
      try { $p=New-Object IO.Pipes.NamedPipeClientStream('.',"discord-ipc-$i",[IO.Pipes.PipeDirection]::InOut); $p.Connect(300); $script:DiscPipe=$p } catch {}
    }
    if (-not $script:DiscPipe) { return (Discord-Fail 'Discord: the Discord desktop app is not running (or is the web version).') }
    Discord-Send 0 @{ v=1; client_id=[string]$Cfg.DiscordAppId }
    $r=Discord-Read
    if ($r -notmatch 'READY') { return (Discord-Fail "Discord rejected the Application ID. Reply: $r") }
    $ts=[int64][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    Discord-Send 1 @{ cmd='SET_ACTIVITY'; nonce=[guid]::NewGuid().ToString(); args=@{ pid=$PID; activity=@{ details=$details; state=$state; timestamps=@{ start=$ts }; assets=@{ large_image='crash'; large_text='Crash PSP Recomp' } } } }
    $r=Discord-Read
    if ($r -match '"evt":"ERROR"') { return (Discord-Fail "Discord refused the activity: $r") }
    $script:DiscStatus='Discord Rich Presence is ON. Check your Discord profile.'; Log $script:DiscStatus; $true
  } catch { Discord-Fail "Discord presence failed: $($_.Exception.Message)" }
}
function Export-Art {
  $src=$null
  if ($Cfg.IconSource -and (Test-Path $Cfg.IconSource)) { $src=$Cfg.IconSource } elseif (Test-Path (Join-Path $Here 'crash.png')) { $src=Join-Path $Here 'crash.png' }
  if (-not $src) { Log 'No image found. Use "Set icon from image" first.'; return }
  $img=[Drawing.Image]::FromFile($src); $bmp=New-Object Drawing.Bitmap(1024,1024); $g=[Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode='HighQualityBicubic'; $g.DrawImage($img,0,0,1024,1024); $g.Dispose(); $img.Dispose()
  $out=Join-Path $Here 'discord_art_crash.png'; $bmp.Save($out,[Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
  Log "Saved $out - upload it in the Discord portal as an Art Asset named: crash"
  Start-Process explorer.exe "/select,`"$out`""
}
function Show-DiscordSetup {
  $f=New-Object Windows.Forms.Form; $f.Text='Discord Rich Presence setup'; $f.Size='560,560'; $f.StartPosition='CenterParent'; $f.BackColor=$Bg; $f.ForeColor=[Drawing.Color]::White; $f.FormBorderStyle='FixedDialog'; $f.MaximizeBox=$false
  $t=New-Object Windows.Forms.Label; $t.Location='16,12'; $t.Size='515,175'; $t.ForeColor=[Drawing.Color]::Gainsboro
  $t.Text=@"
Discord needs a free "application" of yours, and its name is what shows after "Playing".

1. Open the Developer Portal, sign in, click New Application and name it (for example Crash PSP Recomp).
2. On General Information, copy the Application ID and paste it below.
3. Rich Presence > Art Assets: upload a picture named exactly  crash  (the button below makes a 1024x1024 one from your icon). It can take a few minutes to appear.
4. Keep the Discord desktop app open and press Test presence.
5. Tick "Discord Rich Presence" in the launcher; it turns on whenever you press Play.
"@
  $f.Controls.Add($t)
  function DBtn($txt,$x,$y,$w){ $b=New-Object Windows.Forms.Button; $b.Text=$txt; $b.Location="$x,$y"; $b.Size="$w,32"; $b.FlatStyle='Flat'; $b.BackColor=$Wood; $b.ForeColor=[Drawing.Color]::White; $b.FlatAppearance.BorderColor=$Orange; $f.Controls.Add($b); $b }
  $bPortal=DBtn 'Open Discord Developer Portal' 16 195 260
  $tb=New-Object Windows.Forms.TextBox; $tb.Location='16,242'; $tb.Size='330,26'; $tb.Text=[string]$Cfg.DiscordAppId; $tb.BackColor=$Panel; $tb.ForeColor=[Drawing.Color]::White; $f.Controls.Add($tb)
  $bSave=DBtn 'Save ID' 356 238 120
  $bArt=DBtn 'Save art image (1024x1024)' 16 285 260
  $bTest=DBtn 'Test presence' 16 332 260
  $st=New-Object Windows.Forms.Label; $st.Location='16,385'; $st.Size='515,90'; $st.ForeColor=$Aku; $st.Text='Status: not tested yet.'; $f.Controls.Add($st)
  $bPortal.Add_Click({ Start-Process 'https://discord.com/developers/applications' })
  $bSave.Add_Click({
    $v=$tb.Text.Trim()
    if ($v -match '^\d{15,25}$') { $Cfg.DiscordAppId=$v; $Cfg.Discord=$true; $cbDisc.Checked=$true; Save-Cfg; $st.Text='Application ID saved.'; Log 'Discord Application ID saved.' }
    else { $st.Text='That is not an Application ID - it is only digits (17-19 of them).' }
  }.GetNewClosure())
  $bArt.Add_Click({ Export-Art })
  $bTest.Add_Click({
    if ($script:DiscPipe) { Discord-Stop; $bTest.Text='Test presence'; $st.Text='Test stopped.'; return }
    $v=$tb.Text.Trim(); if ($v -match '^\d{15,25}$') { $Cfg.DiscordAppId=$v; Save-Cfg }
    $ok = Discord-Start 'Testing Crash PSP Recomp' 'Setup test' $true
    $st.Text = $script:DiscStatus
    if ($ok) { $bTest.Text='Stop test' }
  }.GetNewClosure())
  $f.Add_FormClosed({ Discord-Stop })
  [void]$f.ShowDialog()
}

# ---------- helpers ----------
function Find-Iso($g) {
  $dir = $txtDir.Text
  if (-not (Test-Path -LiteralPath $dir)) { return $null }
  $f = Get-ChildItem -LiteralPath $dir -Recurse -File -Include *.iso,*.cso,*.pbp,*.zso -ErrorAction SilentlyContinue |
       Where-Object { $_.Name -match $g.Rx -or $_.DirectoryName -match $g.Rx } | Select-Object -First 1
  $f
}
function GameDir($g) { $d = Join-Path $Cfg.Work $g.Id; New-Item -ItemType Directory -Force $d | Out-Null; $d }
function Tool { Join-Path $Cfg.Toolkit 'build\tools\allegrexrecomp\Release\allegrexrecomp.exe' }
function Find-Tool {
  foreach ($p in @('build\tools\allegrexrecomp\Release\allegrexrecomp.exe','build\tools\allegrexrecomp\allegrexrecomp.exe','build\tools\allegrexrecomp\Debug\allegrexrecomp.exe','build\Release\allegrexrecomp.exe','build\allegrexrecomp.exe')) {
    $c = Join-Path $Cfg.Toolkit $p; if (Test-Path $c) { return $c } }
  $null
}
function Find-Module($g) {
  # A DECRYPTED module (ELF/PRX). Retail EBOOT.BIN is encrypted and psprecomp cannot decrypt it yet.
  $gd = GameDir $g
  foreach ($c in @((Join-Path $gd 'module.elf'),(Join-Path $gd 'EBOOT.BIN'),(Join-Path $txtDir.Text "$($g.Id)_EBOOT.BIN"),(Join-Path $txtDir.Text "$($g.Id).elf"))) {
    if (Test-Path -LiteralPath $c) {
      $b = [IO.File]::ReadAllBytes($c)[0..3]
      if ($b[0] -eq 0x7F -and $b[1] -eq 0x45) { return $c }   # \x7FELF
    }
  }
  # PPSSPP dump folder: match files whose name contains this game's disc id (saved by Inspect)
  $idf = Join-Path $gd 'discid.txt'
  if ((Test-Path $Cfg.DumpDir) -and (Test-Path $idf)) {
    $id = (Get-Content $idf -Raw).Trim()
    foreach ($f in Get-ChildItem -LiteralPath $Cfg.DumpDir -File -ErrorAction SilentlyContinue) {
      if ($id -and $f.Name -match [regex]::Escape($id)) {
        $b = [IO.File]::ReadAllBytes($f.FullName)[0..3]
        if ($b[0] -eq 0x7F -and $b[1] -eq 0x45) { return $f.FullName }
      }
    }
  }
  $null
}
function Run($exe, $argList, $cwd) {
  Log "> $exe $($argList -join ' ')"
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $exe
  $psi.Arguments = ($argList | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
  if ($cwd) { $psi.WorkingDirectory = $cwd }
  foreach ($k in $script:EnvExtra.Keys) { $psi.EnvironmentVariables[$k] = [string]$script:EnvExtra[$k] }
  $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
  try { $p = [Diagnostics.Process]::Start($psi) } catch { Log "FAILED to start: $($_.Exception.Message)"; return -1 }
  $outT = $p.StandardOutput.ReadLineAsync(); $errT = $p.StandardError.ReadLineAsync()
  while (-not $p.HasExited -or $outT -or $errT) {
    if ($outT -and $outT.IsCompleted) { if ($outT.Result -ne $null) { Log $outT.Result; $outT = $p.StandardOutput.ReadLineAsync() } else { $outT = $null } }
    if ($errT -and $errT.IsCompleted) { if ($errT.Result -ne $null) { Log $errT.Result; $errT = $p.StandardError.ReadLineAsync() } else { $errT = $null } }
    [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 15
    if ($p.HasExited -and -not $outT -and -not $errT) { break }
  }
  $p.WaitForExit(); Log "exit code $($p.ExitCode)"; $p.ExitCode
}
function Refresh-Status {
  foreach ($g in $Games) {
    $iso = Find-Iso $g; $mod = Find-Module $g; $gd = GameDir $g
    $t = if ($iso) { "Disc: $($iso.Name)" } else { "Disc: NOT FOUND in games folder (looking for a file with '$($g.Rx)' in its name)" }
    $t += "`r`n"
    $t += if ($mod) { "Decrypted module: $(Split-Path $mod -Leaf)" } else { "Decrypted module: missing - dump it from PPSSPP and save as work\$($g.Id)\module.elf" }
    $built = [bool](Game-Exe $gd)
    $t += if ($built) { '   |   Built: yes' } else { '   |   Built: no' }
    $panels[$g.Id].Status.Text = $t
  }
}

# ---------- stages ----------
function Fetch-Extract($d) {
  $bin = Join-Path $Tools $d.Bin
  if (Test-Path (Join-Path $bin $d.Probe)) { return $true }
  New-Item -ItemType Directory -Force $d.Dest | Out-Null
  $zip = Join-Path $Tools ("dl_$($d.Name).zip")
  Log "Downloading $($d.Name) (one time only, please wait; the window may look idle)..."
  $j = Start-Job -ScriptBlock { param($u,$z,$dest)
      $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
      Invoke-WebRequest -Uri $u -OutFile $z -UseBasicParsing
      if (Get-Command tar -ErrorAction SilentlyContinue) { & tar -xf $z -C $dest } else { Expand-Archive -LiteralPath $z -DestinationPath $dest -Force }
      Remove-Item $z -Force } -ArgumentList $d.Url,$zip,$d.Dest
  while ($j.State -eq 'Running') { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 150 }
  $r = Receive-Job $j 2>&1 | Out-String; Remove-Job $j -Force
  if (-not (Test-Path (Join-Path $bin $d.Probe))) { Log "Could not install $($d.Name): $r"; Log 'Check your internet connection / firewall and click the button again.'; return $false }
  Log "$($d.Name) ready."; $true
}
function Ensure-Tools {
  foreach ($d in $ToolDefs) { if (-not (Fetch-Extract $d)) { return $false } }
  $env:PATH = ((($ToolDefs | ForEach-Object { Join-Path $Tools $_.Bin }) -join ';') + ';' + $env:PATH)
  $true
}
function CC-Args {
  $bin = Join-Path $Tools 'llvm-mingw-20241030-ucrt-x86_64\bin'
  $rc = Join-Path $bin 'x86_64-w64-mingw32-windres.exe'; if (-not (Test-Path $rc)) { $rc = Join-Path $bin 'llvm-windres.exe' }
  $cc = (Join-Path $bin 'clang.exe').Replace('\','/'); $rc = $rc.Replace('\','/')
  @('-G','Ninja','-DCMAKE_BUILD_TYPE=Release',"-DCMAKE_C_COMPILER=$cc","-DCMAKE_RC_COMPILER=$rc")
}
function Reset-IfWrongGen($dir) {
  $cc = Join-Path $dir 'CMakeCache.txt'
  if ((Test-Path $cc) -and -not (Select-String -Path $cc -Pattern 'CMAKE_GENERATOR:INTERNAL=Ninja' -Quiet)) { Remove-Item $dir -Recurse -Force; Log "Removed an old build folder made with another compiler: $dir" }
}
function Game-Exe($gd) { foreach ($p in 'build\game.exe','build\Release\game.exe') { $c = Join-Path $gd $p; if (Test-Path $c) { return $c } }; $null }
function Stage-Toolkit($g) {
  if (-not (Ensure-Tools)) { return }
  if (-not (Test-Path (Join-Path $Cfg.Toolkit 'CMakeLists.txt'))) {
    Log 'Downloading psprecomp source...'
    $tmp = Join-Path $Tools 'src'; New-Item -ItemType Directory -Force $tmp | Out-Null
    $zip = Join-Path $tmp 'psprecomp.zip'
    try {
      $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
      Invoke-WebRequest -Uri 'https://github.com/sp00nznet/psprecomp/archive/refs/heads/main.zip' -OutFile $zip -UseBasicParsing
      Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
    } catch { Log "Download failed: $($_.Exception.Message)"; return }
    if (Test-Path $Cfg.Toolkit) { Remove-Item $Cfg.Toolkit -Recurse -Force }
    New-Item -ItemType Directory -Force (Split-Path $Cfg.Toolkit) | Out-Null
    Move-Item (Join-Path $tmp 'psprecomp-main') $Cfg.Toolkit; Remove-Item $zip -Force
  }
  $b = Join-Path $Cfg.Toolkit 'build'; Reset-IfWrongGen $b
  if ((Run 'cmake' (@('-S',$Cfg.Toolkit,'-B',$b) + (CC-Args)) $Here) -ne 0) { Log 'Configure failed - see the log above.'; return }
  if ((Run 'cmake' @('--build',$b) $Here) -ne 0) { return }
  if (Find-Tool) { Log "OK: toolkit built -> $(Find-Tool)" } else { Log 'Build finished but allegrexrecomp.exe was not found.' }
}
function Need-Tool { $t = Find-Tool; if (-not $t) { Log 'Toolkit not built yet. Run "1 Toolkit" first.' }; $t }
function Stage-Inspect($g) {
  $t = Need-Tool; if (-not $t) { return }
  $iso = Find-Iso $g; if (-not $iso) { Log 'Disc image not found.'; return }
  if ($iso.Extension -in '.cso','.zso') { Log "$($iso.Name) is compressed. psprecomp reads plain .iso: decompress it first (PPSSPP can convert, or use maxcso --decompress)."; return }
  $start = $log.TextLength
  Run $t @('info',$iso.FullName) $null | Out-Null
  $m = [regex]::Match($log.Text.Substring($start), '[A-Z]{4}\d{5}')
  if ($m.Success) { Set-Content (Join-Path (GameDir $g) 'discid.txt') $m.Value; Log "Disc ID: $($m.Value)" }
  Run $t @('ls',$iso.FullName) $null | Out-Null
}
function Stage-Extract($g) {
  $t = Need-Tool; if (-not $t) { return }
  $iso = Find-Iso $g; if (-not $iso) { Log 'Disc image not found.'; return }
  if ($iso.Extension -in '.cso','.zso') { Log 'Compressed image: decompress to .iso first.'; return }
  $out = Join-Path (GameDir $g) 'umd'
  New-Item -ItemType Directory -Force $out | Out-Null
  Run $t @('extract',$iso.FullName,'PSP_GAME',$out) $null | Out-Null
  Log "Game data extracted to $out (this stands in for the UMD)."
}
$LoadBase = '0x08804000'
function Make-Reloc($g,$t,$mod) {
  $rel = Join-Path (GameDir $g) 'module.reloc.bin'
  if ((Test-Path $rel) -and ((Get-Item $rel).LastWriteTime -gt (Get-Item $mod).LastWriteTime)) { return $rel }
  Log "Relocating the module to $LoadBase (needed because these games have two memory segments)..."
  if ((Run $t @('relocate',$mod,$LoadBase,$rel) $null) -ne 0) { return $null }
  $rel
}
function Stage-Emit($g) {
  $t = Need-Tool; if (-not $t) { return }
  $mod = Find-Module $g
  if (-not $mod) {
    Log "No decrypted module for $($g.Name)."
    Log "psprecomp cannot decrypt retail EBOOT.BIN yet (its roadmap phase 2b). Dump it with PPSSPP:"
    Log "  Games list -> right-click the game -> Dev tools / Developer tools -> 'Dump decrypted EBOOT.BIN'"
    Log "  and save it as: $(Join-Path (GameDir $g) 'module.elf')"
    return
  }
  $gen = Join-Path (GameDir $g) 'host\gen'
  New-Item -ItemType Directory -Force $gen | Out-Null
  Run $t @('cover',$mod) $null | Out-Null
  Get-ChildItem $gen -Filter *.c -ErrorAction SilentlyContinue | Remove-Item -Force
  Log "Emitting at load address $LoadBase (relocated)."
  if ((Run $t @('emit',$mod,$gen,'game','--base',$LoadBase) $null) -eq 0) {
    Set-Content -LiteralPath (Join-Path $gen 'emit_base.txt') $LoadBase -Encoding ASCII
    $r = @(Make-Reloc $g $t $mod)[-1]; if (Test-Path -LiteralPath (Join-Path (GameDir $g) 'module.reloc.bin')) { Log "OK: C emitted to $gen. Now click 5 Build." }
  }
}
function Stage-Build($g) {
  if (-not (Ensure-Tools)) { return }
  $gd = GameDir $g; $host_ = Join-Path $gd 'host'
  if (-not (Test-Path (Join-Path $host_ 'gen'))) { Log 'Nothing emitted yet. Run "4 Emit C".'; return }
  $need='host_main.c','CMakeLists.txt','modinfo.h','window_fx.c','postfx.c','postfx.h','game.rc','crash.ico'
  $miss=@($need | Where-Object { -not (Test-Path (Join-Path $Here "host\$_")) })
  if ($miss.Count) { Log "Missing files in $(Join-Path $Here 'host'): $($miss -join ', ')"; Log 'Copy the whole host folder from the latest download into that folder, then click 5 Build again.'; return }
  if (-not (Select-String -Path (Join-Path $Here 'host\host_main.c') -Pattern 'modinfo.h' -Quiet)) { Log "host\host_main.c in $Here is an OLD version. Replace it with the new one, then click 5 Build again."; return }
  Log "Building from host sources in: $(Join-Path $Here 'host')"
  Copy-Item (Join-Path $Here 'host\host_main.c') $host_ -Force
  Copy-Item (Join-Path $Here 'host\CMakeLists.txt') $host_ -Force
  foreach ($f in 'game.rc','crash.ico','window_fx.c','postfx.c','postfx.h','modinfo.h') { Copy-Item (Join-Path $Here "host\$f") $host_ -Force -ErrorAction SilentlyContinue }
  $b = Join-Path $gd 'build'; Reset-IfWrongGen $b
  $cm = @('-S',$host_,'-B',$b) + (CC-Args) + @("-DPSPRECOMP_DIR=$($Cfg.Toolkit.Replace('\','/'))","-DGAME_TITLE=$($g.Title)")
  if ((Run 'cmake' $cm $Here) -ne 0) { return }
  if ((Run 'cmake' @('--build',$b) $Here) -eq 0) { Log "OK: built $(Game-Exe $gd)" }
}
function Stage-Play($g) {
  $gd = GameDir $g; $exe = Game-Exe $gd
  if (-not $exe) { Log 'Not built yet. Run stages 1-5 first.'; return }
  $newest = Get-ChildItem (Join-Path $Here 'host') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($newest -and $newest.LastWriteTime -gt (Get-Item $exe).LastWriteTime) { Log "WARNING: game.exe is older than host\$($newest.Name). Click 5 Build first so the newest code is in it." }
  $mod = Find-Module $g; if (-not $mod) { Log 'Decrypted module missing.'; return }
  if (-not (Test-Path (Join-Path $gd 'host\gen\emit_base.txt'))) { Log 'The C code was generated for the old load address. Click 4 Emit C, then 5 Build, then Play.'; return }
  $t = Find-Tool; if (-not $t) { Log 'Toolkit missing - click 1 Toolkit.'; return }
  $rel = @(Make-Reloc $g $t $mod)[-1]; if (-not $rel -or -not (Test-Path -LiteralPath $rel)) { Log 'Could not create the relocated image.'; return }
  $umd = Join-Path $gd 'umd'
  Log "Launching $($g.Name)... (stdout/stderr below)"
  $Cfg.Scale=[int]$ResOpts[[string]$cbScale.SelectedItem]; $Cfg.Renderer=[string]$cbRend.SelectedItem; $Cfg.MaxFrames=[int]$nuCap.Value; $Cfg.Upscale=$UpMap[[string]$cbUp.SelectedItem]; $Cfg.AA=$AAMap[[string]$cbAA.SelectedItem]; $Cfg.Discord=[bool]$cbDisc.Checked; Save-Cfg
  $script:EnvExtra=@{ PSP_RENDERER=$Cfg.Renderer; PSP_UPSCALE=$Cfg.Upscale; PSP_AA=$Cfg.AA; PSP_IMAGE=$rel; PSP_BASE=$LoadBase }
  $ca=Join-Path $gd 'cheats_active.txt'; if ((Test-Path $ca) -and (Get-Item $ca).Length -gt 0) { $script:EnvExtra['PSP_CHEATS']=$ca; Log 'Cheats active.' }
  if ($Cfg.MaxFrames -gt 0) { $script:EnvExtra['PSP_MAX_FRAMES']=$Cfg.MaxFrames }
  [void](Discord-Start "Playing $($g.Name)" 'Native PSP recompilation')
  Run $exe @($mod,"$($Cfg.Scale)") $umd | Out-Null
  Discord-Stop
  $script:EnvExtra=@{}
}

foreach ($g in $Games) {
  foreach ($k in $panels[$g.Id].Btns.Keys) {
    $panels[$g.Id].Btns[$k].Add_Click({
      param($s,$e)
      $Cfg.GamesDir = $txtDir.Text; Save-Cfg
      $g = $s.Tag.G; $stage = $s.Tag.S
      foreach ($pn in $panels.Values) { foreach ($bb in $pn.Btns.Values) { $bb.Enabled = $false } }
      Log "=== $($g.Name): $stage ==="
      try {
        switch -Wildcard ($stage) {
          '1*' { Stage-Toolkit $g } '2*' { Stage-Inspect $g } '3*' { Stage-Extract $g }
          '4*' { Stage-Emit $g }    '5*' { Stage-Build $g }   'Play' { Stage-Play $g }
        }
      } catch { Log "ERROR: $($_.Exception.Message)" }
      foreach ($pn in $panels.Values) { foreach ($bb in $pn.Btns.Values) { $bb.Enabled = $true } }
      Refresh-Status
    })
  }
}
$btnBrowse.Add_Click({ $d = New-Object Windows.Forms.FolderBrowserDialog; $d.SelectedPath = $txtDir.Text; if ($d.ShowDialog() -eq 'OK') { $txtDir.Text = $d.SelectedPath; Refresh-Status } })
$txtDir.Add_Leave({ Refresh-Status })
$btnAll.Add_Click({ New-Item -ItemType Directory -Force $Cfg.Work | Out-Null; Start-Process explorer.exe $Cfg.Work })
$btnKeys.Add_Click({ Start-Process notepad.exe (Join-Path $Here 'README.md') })

Log 'psprecomp is alpha software. Read README.md for what works and what does not.'
Refresh-Status
# ---------- modern Crash theme: animated header, hover animation, fade-in, rounded borderless window ----------
function Get-Buttons($c) { foreach ($k in $c.Controls) { if ($k -is [Windows.Forms.Button]) { $k }; if ($k.Controls.Count) { Get-Buttons $k } } }
function Step-Ch($a,$b) { $d=$b-$a; $st=$d*0.28; if ([Math]::Abs($st) -lt 1 -and $d -ne 0) { $st=[Math]::Sign($d) }; [int]($a+$st) }
function New-Glow($w,$h,$r,$g,$b,$a) {
  $br=New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle(0,0,$w,$h)),[Drawing.Color]::White,[Drawing.Color]::White,0.0)
  $cb=New-Object Drawing.Drawing2D.ColorBlend 3
  $cb.Colors=@([Drawing.Color]::FromArgb(0,$r,$g,$b),[Drawing.Color]::FromArgb($a,$r,$g,$b),[Drawing.Color]::FromArgb(0,$r,$g,$b)); $cb.Positions=@([single]0,[single]0.5,[single]1)
  $br.InterpolationColors=$cb; $br
}
try {
  $HH=84; $fw=$form.Width; $fh=$form.Height
  $form.Controls[0].Visible=$false
  # make room for the taller header: push everything down 47px, shrink the log so the window height stays the same
  $title=$form.Controls[0]; foreach ($c in @($form.Controls)) { if ($c -ne $title) { $c.Top += 47 } }; $log.Height -= 47
  # rounded borderless window
  $rp=New-Object Drawing.Drawing2D.GraphicsPath; $rr=22
  $rp.AddArc(0,0,$rr,$rr,180,90); $rp.AddArc($fw-$rr,0,$rr,$rr,270,90); $rp.AddArc($fw-$rr,$fh-$rr,$rr,$rr,0,90); $rp.AddArc(0,$fh-$rr,$rr,$rr,90,90); $rp.CloseFigure()
  $form.FormBorderStyle='None'; $form.Region=New-Object Drawing.Region($rp)
  $form.Add_Paint({ param($s,$e) $e.Graphics.SmoothingMode='AntiAlias'; $pn=New-Object Drawing.Pen([Drawing.Color]::FromArgb(200,255,138,10),4); $e.Graphics.DrawPath($pn,$rp); $pn.Dispose() })
  # button hover animation
  $dim=[Drawing.Color]::FromArgb(40,46,78); $script:BA=@{}
  foreach ($b in @(Get-Buttons $form)) {
    $base=$b.BackColor
    if ($base.ToArgb() -eq $Orange.ToArgb()) { $hov=[Drawing.Color]::FromArgb(70,220,120) } else { $hov=[Drawing.Color]::FromArgb(238,112,10) }
    $script:BA[$b]=@{ Cur=$base; Tgt=$base; Base=$base; Hov=$hov }
    $b.FlatAppearance.BorderSize=0; $b.Cursor='Hand'
    $b.Add_MouseEnter({ param($s,$e) if ($script:BA.ContainsKey($s)) { $script:BA[$s].Tgt=$script:BA[$s].Hov } })
    $b.Add_MouseLeave({ param($s,$e) if ($script:BA.ContainsKey($s)) { $script:BA[$s].Tgt=$script:BA[$s].Base } })
  }
  # animated header
  $hdr=New-Object Windows.Forms.Panel; $hdr.Location='0,0'; $hdr.Size="$fw,$HH"; $hdr.BackColor=$Bg
  [Windows.Forms.Panel].GetProperty('DoubleBuffered',[Reflection.BindingFlags]'Instance,NonPublic').SetValue($hdr,$true,$null)
  $form.Controls.Add($hdr)
  $script:T=0.0; $script:Hover=''; $script:Drag=$null; $script:HdrImg=$null
  foreach ($p in @($Cfg.IconSource,(Join-Path $Here 'crash.png'))) {
    if ($p -and (Test-Path $p)) { try { $script:HdrMs=New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($p)); $script:HdrImg=[Drawing.Image]::FromStream($script:HdrMs); break } catch {} }
  }
  try { $ff=New-Object Drawing.FontFamily('Segoe UI Black') } catch { $ff=[Drawing.FontFamily]::GenericSansSerif }
  $script:TitlePath=New-Object Drawing.Drawing2D.GraphicsPath
  $script:TitlePath.AddString('CRASH',$ff,[int][Drawing.FontStyle]::Italic,[single]46,(New-Object Drawing.PointF(22,2)),[Drawing.StringFormat]::GenericDefault)
  $script:PenOut=New-Object Drawing.Pen([Drawing.Color]::FromArgb(8,8,28),7); $script:PenOut.LineJoin='Round'
  $script:BrTitle=New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255,140,10))
  $script:Shine=New-Glow 90 $HH 255 255 255 200
  $script:Bar=New-Glow 220 4 255 170 40 255
  $script:SubFont=New-Object Drawing.Font('Segoe UI Semibold',10.5); $script:SubBr=New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(150,190,255))
  $rnd=New-Object Random 7
  $script:Orbs=@(1..16 | ForEach-Object { @{ X=$rnd.Next(0,$fw); Sp=$rnd.Next(12,40)/10.0; R=$rnd.Next(5,17); Ph=$rnd.NextDouble()*6.28; Off=$rnd.Next(0,300) } })
  $hdr.Add_Paint({
    param($s,$e)
    $g=$e.Graphics; $g.SmoothingMode='AntiAlias'; $g.TextRenderingHint='AntiAliasGridFit'
    $w=$s.Width; $h=$s.Height; $t=$script:T
    $rc=New-Object Drawing.Rectangle(0,0,$w,$h)
    $bg=New-Object Drawing.Drawing2D.LinearGradientBrush($rc,[Drawing.Color]::FromArgb(12,16,52),[Drawing.Color]::FromArgb(44,78,178),0.0)
    $g.FillRectangle($bg,$rc); $bg.Dispose()
    foreach ($o in $script:Orbs) {
      $y=$h-(($t*18*$o.Sp+$o.Off) % ($h+40))+20; $x=$o.X+[Math]::Sin($t*1.3+$o.Ph)*14; $a=[int](70+40*[Math]::Sin($t*2+$o.Ph))
      $ob=New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($a,255,140,10)); $g.FillEllipse($ob,[single]$x,[single]$y,[single]$o.R,[single]$o.R); $ob.Dispose()
    }
    $g.DrawPath($script:PenOut,$script:TitlePath); $g.FillPath($script:BrTitle,$script:TitlePath)
    $g.SetClip($script:TitlePath); $sx=[int]((($t*170) % 760)-160)
    $script:Shine.ResetTransform(); $script:Shine.TranslateTransform($sx,0); $g.FillRectangle($script:Shine,$sx,0,90,$h); $g.ResetClip()
    $g.DrawString('PSP RECOMP LAUNCHER',$script:SubFont,$script:SubBr,[single]330,[single]44)
    if ($script:HdrImg) { $by=[single](10+14*(1-[Math]::Abs([Math]::Sin($t*3)))); $g.DrawImage($script:HdrImg,[single]($w-170),$by,[single]60,[single]60) }
    $busy = -not $panels[$Games[0].Id].Btns['Play'].Enabled
    $lb=New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(90,255,138,10)); $g.FillRectangle($lb,0,$h-3,$w,3); $lb.Dispose()
    if ($busy) { $bx=[int]((($t*480) % ($w+260))-220); $script:Bar.ResetTransform(); $script:Bar.TranslateTransform($bx,0); $g.FillRectangle($script:Bar,$bx,$h-4,220,4) }
    # window buttons
    foreach ($cb in @(@{K='min';X=$w-84;C=[Drawing.Color]::FromArgb(90,255,255,255)},@{K='close';X=$w-44;C=[Drawing.Color]::FromArgb(235,52,40)})) {
      if ($script:Hover -eq $cb.K) { $hb=New-Object Drawing.SolidBrush($cb.C); $g.FillEllipse($hb,[single]$cb.X,[single]10,[single]32,[single]28); $hb.Dispose() }
      $wp=New-Object Drawing.Pen([Drawing.Color]::White,2); $cx=$cb.X+16
      if ($cb.K -eq 'close') { $g.DrawLine($wp,$cx-5,19,$cx+5,29); $g.DrawLine($wp,$cx+5,19,$cx-5,29) } else { $g.DrawLine($wp,$cx-5,28,$cx+5,28) }
      $wp.Dispose()
    }
  })
  $hit = { param($x,$y) if ($y -ge 8 -and $y -le 40) { if ($x -ge $fw-46 -and $x -le $fw-8) { return 'close' }; if ($x -ge $fw-86 -and $x -le $fw-48) { return 'min' } }; '' }
  $hdr.Add_MouseMove({ param($s,$e)
    $script:Hover = & $hit $e.X $e.Y
    if ($script:Drag -and $e.Button -eq 'Left') { $form.Location = New-Object Drawing.Point(($form.Left+$e.X-$script:Drag.X),($form.Top+$e.Y-$script:Drag.Y)) }
  })
  $hdr.Add_MouseLeave({ $script:Hover='' })
  $hdr.Add_MouseDown({ param($s,$e) if ($e.Button -eq 'Left') { $k = & $hit $e.X $e.Y; if ($k -eq 'close') { $form.Close() } elseif ($k -eq 'min') { $form.WindowState='Minimized' } else { $script:Drag=@{X=$e.X;Y=$e.Y} } } })
  $hdr.Add_MouseUp({ $script:Drag=$null })
  # one timer drives header, button easing and fade-in
  $tm=New-Object Windows.Forms.Timer; $tm.Interval=33
  $tm.Add_Tick({
    try {
      $script:T += 0.033
      if ($form.Opacity -lt 1) { $form.Opacity=[Math]::Min(1.0,$form.Opacity+0.07) }
      foreach ($b in @($script:BA.Keys)) {
        $en=$script:BA[$b]; if ($b.Enabled) { $tg=$en.Tgt } else { $tg=$dim }; $c=$en.Cur
        $nc=[Drawing.Color]::FromArgb(255,(Step-Ch $c.R $tg.R),(Step-Ch $c.G $tg.G),(Step-Ch $c.B $tg.B))
        if ($nc.ToArgb() -ne $c.ToArgb()) { $en.Cur=$nc; $b.BackColor=$nc; $b.FlatAppearance.MouseOverBackColor=$nc; $b.FlatAppearance.MouseDownBackColor=$nc }
      }
      $hdr.Invalidate()
    } catch { $form.Opacity=1 }
  })
  $tm.Start(); $form.Add_FormClosed({ $tm.Stop() })
  $form.Opacity=0
} catch { $form.Opacity=1; Log "Theme could not be applied (classic look used): $($_.Exception.Message)" }

$form.Add_FormClosing({ Discord-Stop })
[void]$form.ShowDialog()
