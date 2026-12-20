param([switch]$SelfTest,[switch]$InventoryOnly,[switch]$UiSmoke)
$ErrorActionPreference='Stop'
$names=@('ChatGPT','OpenCode','Hex','FreeLLMAPI')
function Test-Identity($app,[string]$id,[string]$path){
 [bool]($app.Id -and (($id -and $id -eq $app.Id) -or ($path -and $app.Paths -contains $path)))
}
function Get-McpNames([string]$body,[bool]$toml){
 if($toml){
  foreach($m in [regex]::Matches($body,'(?m)^\s*\[\s*mcp_servers\s*\.\s*(?:"([^"\r\n]+)"|''([^''\r\n]+)''|([A-Za-z0-9_-]+))\s*\]\s*(?:#.*)?$')){
   foreach($i in 1..3){if($m.Groups[$i].Success){$m.Groups[$i].Value;break}}
  }
 }else{
  $o=[System.Text.Json.JsonDocumentOptions]::new()
  $o.CommentHandling=[System.Text.Json.JsonCommentHandling]::Skip
  $o.AllowTrailingCommas=$true
  $d=[System.Text.Json.JsonDocument]::Parse($body,$o)
  try {
   $map=[System.Text.Json.JsonElement]::new()
   if($d.RootElement.ValueKind -eq 'Object' -and $d.RootElement.TryGetProperty('mcp',[ref]$map) -and $map.ValueKind -eq 'Object'){
    foreach($p in $map.EnumerateObject()){$p.Name}
   }
  }finally{$d.Dispose()}
 }
}
function Get-Decision([string]$phase,[bool]$found,[bool]$elapsed,[bool]$relaunch){
 if($phase -eq 'Closing' -and -not $found){if($relaunch){'Launch'}else{'QuitConfirmed'}}
 elseif($phase -eq 'Launching' -and $found){'RestartConfirmed'}
 elseif($elapsed){'TimedOut'}else{'Wait'}
}
if($SelfTest){
 $a=@{Id='Trusted!App';Paths=@('C:\Apps\app.exe')}
 $t=@(
 (Test-Identity $a 'Trusted!App' ''),
 (Test-Identity $a '' 'C:\Apps\app.exe'),
 (-not (Test-Identity $a '' 'C:\Temp\app.exe')),
 (-not (Test-Identity @{Id='';Paths=$a.Paths} 'Trusted!App' 'C:\Apps\app.exe')),
 ((@(Get-McpNames (@('[mcp_servers.docs]','[mcp_servers.docs.env]','secret="test"') -join [char]10) $true) -join ',') -eq 'docs'),
 ((@(Get-McpNames '{"mcp":{/* comment */"notes":{"token":"test"},}}' $false) -join ',') -eq 'notes'),
 (@(Get-McpNames '{"mcp":[]}' $false).Count -eq 0),
 ((Get-Decision 'Closing' $true $false $true) -eq 'Wait'),
 ((Get-Decision 'Closing' $true $true $true) -eq 'TimedOut'),
 ((Get-Decision 'Closing' $false $false $true) -eq 'Launch'),
 ((Get-Decision 'Closing' $false $false $false) -eq 'QuitConfirmed'),
 ((Get-Decision 'Launching' $true $false $true) -eq 'RestartConfirmed'),
 ((Get-Decision 'Launching' $false $true $true) -eq 'TimedOut')
 )
 if($t -contains $false){throw "Self-test failed: $($t -join ',')"}; "$($t.Count) checks passed";return
}
function Get-Catalog {
 $starts=@(Get-StartApps)
 $shortcuts=@()
 try{
  $ws=New-Object -ComObject WScript.Shell
  foreach($dir in @([Environment]::GetFolderPath('Programs'),[Environment]::GetFolderPath('CommonPrograms'))){
   if($dir){$shortcuts+=@(Get-ChildItem -LiteralPath $dir -Filter '*.lnk' -File -Recurse -ErrorAction SilentlyContinue | Where-Object BaseName -in $names)}
  }
 } catch {}
 foreach($n in $names){
  $m=@($starts | Where-Object Name -eq $n)
  $id=if($m.Count -eq 1 -and $m[0].AppID -match '^[A-Za-z0-9._!{}-]+$'){[string]$m[0].AppID}else{''}
  $p=@()
  if($id){
   foreach($l in @($shortcuts | Where-Object BaseName -eq $n)){
    try{
     $target=$ws.CreateShortcut($l.FullName).TargetPath
     if([IO.Path]::IsPathRooted($target) -and (Test-Path -LiteralPath $target -PathType Leaf) -and [IO.Path]::GetFileNameWithoutExtension($target) -match ('^'+[regex]::Escape($n)+'(?:[ _-]Desktop)?$')){$p+=$target}
    }catch{}
   }
  }
  [pscustomobject]@{Name=$n;Id=$id;Paths=@($p|Sort-Object -Unique);Discovery=if($id){'Found'}elseif($m.Count -gt 1){'Ambiguous'}else{'Not found'}}
 }
}
if($InventoryOnly){Get-Catalog | Select-Object Name,Discovery;return}
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class LocalAppIdentity {
 [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int id);
 [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] static extern int GetApplicationUserModelId(IntPtr p, ref uint size, StringBuilder id);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr p);
 public static string Read(int pid) {
  IntPtr p=OpenProcess(0x1000,false,pid);
  if(p==IntPtr.Zero) return "";
  try {
   uint size=0;
   if(GetApplicationUserModelId(p,ref size,null)!=122 || size<2 || size>1024) return "";
   var b=new StringBuilder((int)size);
   return GetApplicationUserModelId(p,ref size,b)==0? b.ToString() : "";
  } finally {CloseHandle(p);}
 }
}
'@
$script:sessionId=[Diagnostics.Process]::GetCurrentProcess().SessionId
function Get-Processes {
 $result=@{}
 foreach($a in $script:catalog){$result[$a.Name]=[Collections.Generic.List[object]]::new()}
 foreach($p in Get-Process){
  try{
   if($p.SessionId -ne $script:sessionId -or $p.Id -eq $PID){continue}
   $id=[LocalAppIdentity]::Read($p.Id)
   $path=$p.Path
   foreach($a in $script:catalog){if(Test-Identity $a $id $path){$result[$a.Name].Add($p)}}
  }catch{}
 }
 return $result
}
function Start-App($app){
 if(-not $app.Id){throw 'No unique Start entry.'}
 Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('shell:AppsFolder\'+$app.Id)
}
function New-Grid($headers){
 $g=[Windows.Forms.DataGridView]::new()
 $g.Dock='Fill';$g.ReadOnly=$true;$g.SelectionMode='FullRowSelect';$g.MultiSelect=$false
 $g.AllowUserToAddRows=$false;$g.AllowUserToDeleteRows=$false;$g.RowHeadersVisible=$false;$g.AutoSizeColumnsMode='Fill'
 foreach($h in $headers){[void]$g.Columns.Add($h,$h)}
 $g
}
[Windows.Forms.Application]::EnableVisualStyles()
$form=[Windows.Forms.Form]::new()
$form.Text='Windows AI Control Center';$form.StartPosition='CenterScreen';$form.Width=900;$form.Height=480
$form.MinimumSize=[Drawing.Size]::new(680,350)
$tabs=[Windows.Forms.TabControl]::new();$tabs.Dock='Fill'
$at=[Windows.Forms.TabPage]::new('AI apps');$mt=[Windows.Forms.TabPage]::new('MCP inventory')
$tabs.TabPages.AddRange(@($at,$mt));$form.Controls.Add($tabs)
$grid=New-Grid @('App','Windows Start entry','Process status')
$mg=New-Grid @('Source','Server name','Status');$mt.Controls.Add($mg)
$bar=[Windows.Forms.FlowLayoutPanel]::new();$bar.Dock='Bottom';$bar.Height=43;$bar.Padding=[Windows.Forms.Padding]::new(6)
$msg=[Windows.Forms.Label]::new();$msg.Dock='Bottom';$msg.Height=33;$msg.Padding=[Windows.Forms.Padding]::new(8,5,0,0)
$at.Controls.Add($grid);$at.Controls.Add($bar);$at.Controls.Add($msg)
$script:pending=$null
function Add-Button([string]$label,[scriptblock]$onClick){
 $b=[Windows.Forms.Button]::new();$b.Text=$label;$b.AutoSize=$true;$b.Add_Click($onClick);$bar.Controls.Add($b);$b
}
function Selected {
 if($grid.SelectedRows.Count -eq 1){$name=$grid.SelectedRows[0].Cells[0].Value;$script:catalog|Where-Object Name -eq $name}
}
function Refresh-Apps($processes) {
 for($i=0;$i -lt $script:catalog.Count;$i++){
  $a=$script:catalog[$i]
  if($grid.Rows.Count -le $i){[void]$grid.Rows.Add($a.Name,'','')}
  $grid.Rows[$i].Cells[1].Value=$a.Discovery
  $grid.Rows[$i].Cells[2].Value=if($processes[$a.Name].Count){'Running (verified)'}else{'No verified process found'}
 }
}
function Refresh-Mcp {
 $mg.Rows.Clear()
 $ch=$env:CODEX_HOME;if(-not $ch){$ch=Join-Path $HOME '.codex'}
 $root=Join-Path $HOME '.config\opencode'
 $sources=@(
  @{Label='Codex';Path=(Join-Path $ch 'config.toml');Toml=$true},
  @{Label='OpenCode JSON';Path=(Join-Path $root 'opencode.json');Toml=$false},
  @{Label='OpenCode JSONC';Path=(Join-Path $root 'opencode.jsonc');Toml=$false}
 )
 foreach($s in $sources){
  try{
   if(-not (Test-Path -LiteralPath $s.Path -PathType Leaf)){continue}
   if((Get-Item -LiteralPath $s.Path).Length -gt 1MB){throw 'File too large'}
   foreach($n in @(Get-McpNames (Get-Content -LiteralPath $s.Path -Raw) $s.Toml | Sort-Object -Unique)){[void]$mg.Rows.Add($s.Label,$n,'Configured; health not tested')}
  }catch{[void]$mg.Rows.Add($s.Label,'','Could not read or parse')}
 }
 if(-not $mg.Rows.Count){[void]$mg.Rows.Add('User-level Codex and OpenCode','','No supported server entries found')}
}
function Refresh-Both {
 $script:catalog=@(Get-Catalog)
 Refresh-Apps (Get-Processes)
 Refresh-Mcp
}
function Request-Close([bool]$restart){
 if($script:pending){return}
 $a=Selected;if(-not $a){return}
 $w=@((Get-Processes)[$a.Name]|Where-Object {$_.MainWindowHandle -ne 0})
 if($w.Count -ne 1){$msg.Text='No single verified window. Quit from the app menu or tray.';return}
 $label=if($restart){'Restart'}else{'Quit'}
 if([Windows.Forms.MessageBox]::Show($form,($label+' '+$a.Name+'? Save work and end any active call first.'),$label,'OKCancel','Warning') -ne 'OK'){return}
 try {
  $p=@((Get-Processes)[$a.Name]|Where-Object {$_.Id -eq $w[0].Id -and $_.StartTime -eq $w[0].StartTime -and $_.MainWindowHandle -ne 0})
  if($p.Count -ne 1 -or -not $p[0].CloseMainWindow()){$msg.Text='Could not confirm a polite close request.';return}
  $script:pending=@{App=$a;Restart=$restart;Phase='Closing';Until=[DateTime]::UtcNow.AddSeconds(15)}
  $msg.Text='Waiting for the verified process to exit...'
 }catch{$msg.Text='The app could not be closed. Nothing was force-stopped.'}
}
$refresh=Add-Button 'Refresh inventory' {try{Refresh-Both;$msg.Text='Refreshed.'}catch{$msg.Text='Could not refresh Windows inventory.'}}
$launch=Add-Button 'Launch' {
 if($script:pending){return}
 $a=Selected;if($a){try{Start-App $a;$msg.Text='Launch requested; check process status to confirm.'}catch{$msg.Text='No usable Start entry.'}}
}
$quit=Add-Button 'Quit' {Request-Close $false}
$restart=Add-Button 'Restart' {Request-Close $true}
$null=Add-Button 'Find installer' {
 $a=Selected;if(-not $a){return}
 try{
  Start-Process ('ms-windows-store://search/?query='+[Uri]::EscapeDataString($a.Name))
  $msg.Text='Opened Microsoft Store search only. Verify the publisher; not every tool is listed.'
 }catch{$msg.Text='Microsoft Store could not open. Use the vendor''s official installer.'}
}
$timer=[Windows.Forms.Timer]::new();$timer.Interval=3000
$timer.Add_Tick({
 try{
  $ps=Get-Processes
  if($script:pending){
   $o=$script:pending
   $decision=Get-Decision $o.Phase ($ps[$o.App.Name].Count -gt 0) ([DateTime]::UtcNow -ge $o.Until) $o.Restart
   switch($decision){
    Launch {try{Start-App $o.App;$o.Phase='Launching';$o.Until=[DateTime]::UtcNow.AddSeconds(15);$msg.Text='Relaunch requested; verifying...'}catch{$script:pending=$null;$msg.Text='App exited, but Windows did not accept relaunch.'}}
    QuitConfirmed {$script:pending=$null;$msg.Text='No verified app process remains.'}
    RestartConfirmed {$script:pending=$null;$msg.Text='Restart verified.'}
    TimedOut {$script:pending=$null;$msg.Text=if($o.Phase -eq 'Closing'){'Still running. Use the app menu or tray; nothing was forced.'}else{'Launch requested but not verified.'}}
   }
  }
  $enable=(-not $script:pending)
  foreach($b in @($refresh,$launch,$quit,$restart)){$b.Enabled=$enable}
  Refresh-Apps $ps
 }catch{$msg.Text='Could not verify process state.'}
})
$form.Add_Shown({try{Refresh-Both;$msg.Text='No changes are made until you use a control.';$timer.Start()}catch{$msg.Text='Windows inventory unavailable.'}})
$form.Add_FormClosed({$timer.Stop();$timer.Dispose()})
if($UiSmoke){
 Refresh-Both
 if($grid.Rows.Count -ne 4 -or $mg.Rows.Count -lt 1){throw 'UI population failed.'}
 'Both UI tabs constructed and populated';$form.Dispose();$timer.Dispose();return
}
[void]$form.ShowDialog()

