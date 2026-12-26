param([switch]$SelfTest,[switch]$InventoryOnly,[switch]$UiSmoke,[switch]$RuntimeAudit,[switch]$NativeHotkeySmoke)
$ErrorActionPreference='Stop'
$directory=@(
 @{Name='ChatGPT'; Group='Assistant'; Vendor='OpenAI'; Url='https://chatgpt.com/download/'},
 @{Name='OpenCode'; Group='Coding'; Vendor='OpenCode'; Url='https://opencode.ai/desktop'},
 @{Name='Hex'; Group='Dictation'; Vendor=''; Url=''},
 @{Name='FreeLLMAPI'; Group='Routing'; Vendor=''; Url=''},
 @{Name='Ollama'; Group='Local models'; Vendor='Ollama'; Url='https://ollama.com/download/windows'},
 @{Name='LM Studio'; Group='Local models'; Vendor='LM Studio'; Url='https://lmstudio.ai/download'}
)
$names=@($directory | ForEach-Object Name)
function Get-InstallState([string]$start,[bool]$registered,[int]$processCount){
 if($processCount -gt 0){return 'Installed'}
 if($start -in @('Found','Listed; launch unavailable') -or $registered){return 'Installed'}
 if($start -eq 'Ambiguous'){return 'Needs review'}
 'Not detected'
}
function Get-ViewMatch($app,[string]$view,[string]$search){
 if($view -eq 'Installed' -and $app.Install -ne 'Installed'){return $false}
 if($search -and ("$($app.Name) $($app.Group) $($app.Vendor)".IndexOf($search,[StringComparison]::OrdinalIgnoreCase) -lt 0)){return $false}
 $true
}
function Read-UninstallRecords {
 $roots=@('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
          'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
          'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')
 foreach($root in $roots){
  foreach($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)){
   try{
    $v=Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop
    if($v.DisplayName -in $names){
     [pscustomobject]@{Name=$v.DisplayName; Version=[string]$v.DisplayVersion; Icon=[string]$v.DisplayIcon}
    }
   }catch{}
  }
 }
}
function Read-AppIconPath([string]$icon,[string]$name){
 if(-not $icon){return}
 $p=[Environment]::ExpandEnvironmentVariables(($icon -replace ',\s*-?\d+\s*$','').Trim().Trim('"'))
 if([IO.Path]::IsPathRooted($p) -and [IO.Path]::GetExtension($p) -eq '.exe' -and [IO.Path]::GetFileNameWithoutExtension($p) -match ('^'+[regex]::Escape($name)+'(?:[ _-]Desktop)?$') -and (Test-Path -LiteralPath $p -PathType Leaf)){$p}
}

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
 ((Get-Decision 'Launching' $false $true $true) -eq 'TimedOut'),
 ((Get-InstallState 'Listed; launch unavailable' $false 0) -eq 'Installed'),
 ((Get-InstallState 'Not found' $true 0) -eq 'Installed'),
 ((Get-InstallState 'Not found' $false 0) -eq 'Not detected'),
 ((Get-InstallState 'Ambiguous' $false 0) -eq 'Needs review'),
 (Get-ViewMatch @{Name='LM Studio';Group='Local models';Vendor='';Install='Not detected'} 'Discover' 'local'),
 (-not (Get-ViewMatch @{Name='LM Studio';Install='Not detected'} 'Installed' ''))
 )
 if($t -contains $false){throw "Self-test failed: $($t -join ',')"}; "$($t.Count) checks passed";return
}
function Get-Catalog {
 $starts=@(Get-StartApps)
 $records=@(Read-UninstallRecords)
 $shortcuts=@()
 try{
  $ws=New-Object -ComObject WScript.Shell
  foreach($dir in @([Environment]::GetFolderPath('Programs'),[Environment]::GetFolderPath('CommonPrograms'))){
   if($dir){$shortcuts+=@(Get-ChildItem -LiteralPath $dir -Filter '*.lnk' -File -Recurse -ErrorAction SilentlyContinue | Where-Object BaseName -in $names)}
  }
 } catch {}
 foreach($entry in $directory){
  $n=$entry.Name
  $rec=@($records | Where-Object Name -eq $n)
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
  if($id){$p+=@($rec | ForEach-Object {Read-AppIconPath $_.Icon $n})}
  $discovery=if($id){'Found'}elseif($m.Count -gt 1){'Ambiguous'}elseif($m.Count -eq 1){'Listed; launch unavailable'}else{'Not found'}
  [pscustomobject]@{Name=$n;Id=$id;Paths=@($p|Sort-Object -Unique);Discovery=$discovery;Registered=[bool]$rec.Count;Group=$entry.Group;Vendor=$entry.Vendor;Url=$entry.Url;Version=(@($rec.Version | Where-Object {$_} | Sort-Object -Unique) -join ', ');Install=(Get-InstallState $discovery ([bool]$rec.Count) 0)}
 }
}
if($InventoryOnly){Get-Catalog | Select-Object Name,Discovery,Install;return}
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,UIAutomationClient,UIAutomationTypes
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class LocalThemeCaption {
 [DllImport("dwmapi.dll")]
 private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int flag, int size);
 public static void Apply(IntPtr hwnd, bool dark) {
  int value=dark ? 1 : 0;
  DwmSetWindowAttribute(hwnd,20,ref value,sizeof(int));
  int corners=2; DwmSetWindowAttribute(hwnd,33,ref corners,sizeof(int));
 }
}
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
if($RuntimeAudit){
 $script:catalog=@(Get-Catalog);$results=Get-Processes
 foreach($a in $script:catalog){
  [pscustomobject]@{Name=$a.Name;Launch=[bool]$a.Id;Installed=$a.Install;VerifiedProcesses=$results[$a.Name].Count}
 }
 return
}
function Start-App($app){
 if(-not $app.Id){throw 'No unique Start entry.'}
 Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList ('shell:AppsFolder\'+$app.Id)
}
function New-Grid($headers){
 $g=[Windows.Forms.DataGridView]::new()
 $g.Dock='Fill';$g.ReadOnly=$true;$g.SelectionMode='FullRowSelect';$g.MultiSelect=$false
 $g.AllowUserToAddRows=$false;$g.AllowUserToDeleteRows=$false;$g.RowHeadersVisible=$false;$g.AutoSizeColumnsMode='Fill'
 $g.BorderStyle='None';$g.ColumnHeadersBorderStyle='None'
 $g.CellBorderStyle='SingleHorizontal';$g.ColumnHeadersHeight=36
 $g.RowTemplate.Height=42
 $g.DefaultCellStyle.Padding=[Windows.Forms.Padding]::new(10,0,7,0)
 $g.ColumnHeadersDefaultCellStyle.Padding=[Windows.Forms.Padding]::new(10,0,7,0)
 $g.DefaultCellStyle.WrapMode='False'
 foreach($h in $headers){[void]$g.Columns.Add($h,$h)}
 $g
}
$voiceAssembly=Join-Path $PSScriptRoot 'VoiceSwitch\bin\Release\net9.0-windows\VoiceSwitch.dll'
if(-not (Test-Path -LiteralPath $voiceAssembly -PathType Leaf)){throw 'Build the integrated Voice Switch first: dotnet build VoiceSwitch/VoiceSwitch.csproj -c Release'}
Add-Type -Path $voiceAssembly
$instance=$null
if(-not $UiSmoke){
 $instance=[VoiceSwitch.DashboardInstance]::new()
 if(-not $instance.IsPrimary){$instance.Dispose();return}
}
[Windows.Forms.Application]::EnableVisualStyles()
$form=[Windows.Forms.Form]::new()
$iconFile=Join-Path $PSScriptRoot 'AppIcon.ico'
if(Test-Path -LiteralPath $iconFile -PathType Leaf){$form.Icon=[Drawing.Icon]::new($iconFile)}
$form.Text='AI Control Center - Preview 4';$form.StartPosition='CenterScreen';$form.Width=1150;$form.Height=750
$form.MinimumSize=[Drawing.Size]::new(850,590)
$form.AutoScaleMode='Dpi';$form.Font=[Drawing.Font]::new('Segoe UI',10)
$layout=[Windows.Forms.TableLayoutPanel]::new()
$layout.Dock='Fill';$layout.ColumnCount=2;$layout.RowCount=1
[void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute',190))
[void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',100))
$form.Controls.Add($layout)
$nav=[Windows.Forms.FlowLayoutPanel]::new();$nav.Dock='Fill';$nav.FlowDirection='TopDown';$nav.WrapContents=$false
$nav.Padding=[Windows.Forms.Padding]::new(12,20,12,12)
$body=[Windows.Forms.TableLayoutPanel]::new();$body.Dock='Fill';$body.Padding=[Windows.Forms.Padding]::new(22,18,22,12);$body.ColumnCount=1;$body.RowCount=7
foreach($h in 76,70,42){[void]$body.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',$h))}
[void]$body.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent',100))
foreach($h in 56,50,35){[void]$body.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',$h))}
$layout.Controls.Add($nav,0,0);$layout.Controls.Add($body,1,0)
$head=[Windows.Forms.Label]::new();$head.Dock='Fill';$head.Font=[Drawing.Font]::new('Segoe UI Semibold',20)
$head.Text='Overview';$head.Dock='Top';$head.Height=42
$sub=[Windows.Forms.Label]::new();$sub.Dock='Fill';$sub.Padding=[Windows.Forms.Padding]::new(2,1,0,0)
$headerPanel=[Windows.Forms.Panel]::new();$headerPanel.Dock='Fill'
$headerPanel.Controls.Add($sub);$headerPanel.Controls.Add($head)
$metrics=[Windows.Forms.TableLayoutPanel]::new()
$metrics.ColumnCount=3;$metrics.RowCount=1;$metrics.Dock='Fill'
[void]$metrics.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent',100))
$script:stats=@{}
$i=0
foreach($caption in @('Installed','Running now','Not detected')){
 [void]$metrics.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',33.33))
 $card=[Windows.Forms.Panel]::new();$card.Dock='Fill';$card.Margin=[Windows.Forms.Padding]::new(0,0,9,9)
 $number=[Windows.Forms.Label]::new();$number.Dock='Top';$number.Height=34
 $number.Padding=[Windows.Forms.Padding]::new(11,3,0,0);$number.Font=[Drawing.Font]::new('Segoe UI Semibold',17);$number.Text='0'
 $hint=[Windows.Forms.Label]::new();$hint.Dock='Fill';$hint.Padding=[Windows.Forms.Padding]::new(12,0,0,0);$hint.Text=$caption
 $card.Controls.Add($hint);$card.Controls.Add($number);$metrics.Controls.Add($card,$i,0)
 $script:stats[$caption]=@{Panel=$card;Number=$number;Hint=$hint};$i++
}
$search=[Windows.Forms.TextBox]::new();$search.Dock='Top';$search.PlaceholderText='Filter by app, category, or publisher';$search.AccessibleName='Filter apps'
$search.BorderStyle='FixedSingle';$search.Dock='Fill'
$searchShell=[Windows.Forms.TableLayoutPanel]::new();$searchShell.Dock='Fill'
$searchShell.Margin=[Windows.Forms.Padding]::new(0,0,0,9)
$searchShell.Padding=[Windows.Forms.Padding]::new(9,4,9,2);$searchShell.ColumnCount=2;$searchShell.RowCount=1
[void]$searchShell.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute',65))
[void]$searchShell.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',100))
$searchLabel=[Windows.Forms.Label]::new();$searchLabel.Text='Search';$searchLabel.Dock='Fill'
$searchShell.Controls.Add($searchLabel,0,0);$searchShell.Controls.Add($search,1,0)
$stack=[Windows.Forms.Panel]::new();$stack.Dock='Fill'
$grid=New-Grid @('App','Category','Installation','Runtime','Version')
$mg=New-Grid @('Source','Server name','Status')
$stack.Controls.Add($grid);$stack.Controls.Add($mg);$mg.Visible=$false
$voicePanel=if($UiSmoke){[VoiceSwitch.VoicePanel]::CreateTestPanel([bool]$NativeHotkeySmoke)}else{[VoiceSwitch.VoicePanel]::new()}
$stack.Controls.Add($voicePanel);$voicePanel.Visible=$false
$empty=[Windows.Forms.Label]::new();$empty.Dock='Fill';$empty.TextAlign='MiddleCenter';$empty.Visible=$false
$empty.Text='No tools match this filter.';$stack.Controls.Add($empty);$empty.BringToFront()
$detail=[Windows.Forms.Panel]::new();$detail.Dock='Fill';$detail.Margin=[Windows.Forms.Padding]::new(0,7,0,0)
$selectionTitle=[Windows.Forms.Label]::new();$selectionTitle.Dock='Top';$selectionTitle.Height=26
$selectionTitle.Padding=[Windows.Forms.Padding]::new(10,4,0,0);$selectionTitle.Font=[Drawing.Font]::new('Segoe UI Semibold',11)
$selectionMeta=[Windows.Forms.Label]::new();$selectionMeta.Dock='Fill';$selectionMeta.Padding=[Windows.Forms.Padding]::new(10,0,0,0);$selectionMeta.AutoEllipsis=$true
$detail.Controls.Add($selectionMeta);$detail.Controls.Add($selectionTitle)
$bar=[Windows.Forms.FlowLayoutPanel]::new();$bar.Dock='Fill';$bar.Padding=[Windows.Forms.Padding]::new(0,4,0,0);$bar.WrapContents=$false;$bar.AutoScroll=$true
$msg=[Windows.Forms.Label]::new();$msg.Dock='Fill';$msg.Padding=[Windows.Forms.Padding]::new(2,5,0,0);$msg.AutoEllipsis=$true
$body.Controls.Add($headerPanel,0,0);$body.Controls.Add($metrics,0,1);$body.Controls.Add($searchShell,0,2)
$body.Controls.Add($stack,0,3);$body.Controls.Add($detail,0,4);$body.Controls.Add($bar,0,5);$body.Controls.Add($msg,0,6)
$script:pending=$null;$script:mode='Overview';$script:processes=@{};$script:navButtons=@{}
$navTitle=[Windows.Forms.Label]::new();$navTitle.Text='AI Control Center';$navTitle.Width=166;$navTitle.Height=54;$navTitle.Font=[Drawing.Font]::new('Segoe UI Semibold',11)
$nav.Controls.Add($navTitle)
foreach($label in 'Overview','Installed','Discover','MCP inventory','Voice Switch'){
 $b=[Windows.Forms.Button]::new();$b.Width=160;$b.Height=42;$b.Text=$label;$b.Tag=$label
 $b.TextAlign='MiddleLeft';$b.Padding=[Windows.Forms.Padding]::new(9,0,0,0);$b.FlatStyle='Flat';$b.FlatAppearance.BorderSize=0
 $b.Add_Click({param($sender,$e) Set-View ([string]$sender.Tag)})
 $script:navButtons[$label]=$b;$nav.Controls.Add($b)
}
function Add-Button([string]$label,[scriptblock]$onClick){
 $b=[Windows.Forms.Button]::new();$b.Text=$label;$b.AutoSize=$true;$b.MinimumSize=[Drawing.Size]::new(84,34)
 $b.Add_Click($onClick);$bar.Controls.Add($b);$b
}
function Selected {
 if($script:mode -in @('Overview','Installed','Discover') -and $grid.SelectedRows.Count -eq 1){$name=$grid.SelectedRows[0].Cells[0].Value;$script:catalog|Where-Object Name -eq $name}
}
function Update-Buttons {
 if(-not $refresh){return}
 $a=Selected
 $busy=[bool]$script:pending
 $refresh.Enabled=(-not $busy)
 $discover=($script:mode -eq 'Discover')
 $managed=($script:mode -in @('Overview','Installed'))
 $launch.Visible=$quit.Visible=$restart.Visible=$managed
 $source.Visible=$store.Visible=$discover
 $detail.Visible=($managed -or $discover)
 $body.RowStyles[4].Height=if($script:mode -in @('MCP inventory','Voice Switch')){0}else{56}
 $selectionTitle.Text=if($a){$a.Name}else{'Select an app'}
 $selectionMeta.Text=if($a){
  $parts=@($a.Group,$a.Install)
  if($a.Vendor){$parts+=$a.Vendor}
  if($a.Version){$parts+=('Version '+$a.Version)}
  $parts -join '  /  '
 }else{'Choose a tool to see the available actions.'}
 $launch.Enabled=($managed -and [bool]$a.Id -and -not $busy)
 $source.Enabled=($discover -and [bool]$a.Url -and -not $busy)
 $store.Enabled=($discover -and [bool]$a -and -not $busy)
 $canClose=$false
 if($a -and $script:processes.ContainsKey($a.Name)){
  $canClose=@($script:processes[$a.Name] | Where-Object { try {$_.MainWindowHandle -ne 0} catch {$false} }).Count -eq 1
 }
 $quit.Enabled=$restart.Enabled=($managed -and $canClose -and -not $busy)
 foreach($b in @($launch,$restart)){
  $primary=($b.Enabled -and (($b -eq $restart) -or -not $restart.Enabled))
  $b.BackColor=if($primary){$script:palette.Selection}else{$script:palette.Surface}
  $b.ForeColor=if($primary){$script:palette.SelectionText}else{$script:palette.Text}
 }
}
function Get-WindowsAppTheme {
 if([Windows.Forms.SystemInformation]::HighContrast){return 'Contrast'}
 try {
  $appMode=Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop
  if($appMode -eq 0){return 'Dark'}
 }catch{}
 'Light'
}
function Set-NavTheme {
 foreach($key in $script:navButtons.Keys){
  $b=$script:navButtons[$key]
  $b.BackColor=if($key -eq $script:mode){$script:palette.Selection}else{$script:palette.Nav}
  $b.ForeColor=if($key -eq $script:mode){$script:palette.SelectionText}else{$script:palette.Text}
  $b.FlatAppearance.MouseOverBackColor=$script:palette.Hover
  $b.FlatAppearance.MouseDownBackColor=$script:palette.Selection
 }
}
function Apply-AppTheme([string]$mode=(Get-WindowsAppTheme),[switch]$Force){
 if(-not $Force -and $script:currentTheme -eq $mode){return}
 $script:currentTheme=$mode
 $sc=[Drawing.SystemColors]
 if($mode -eq 'Dark'){
  $script:palette=@{}
  $hex=@{Base='#202020';Nav='#292929';Surface='#2C2C2C';Alt='#252525';Header='#323232';Text='#F5F5F5';Line='#474747';Selection='#176497';SelectionText='#FFFFFF';Hover='#393939'}
  foreach($key in $hex.Keys){$script:palette[$key]=[Drawing.ColorTranslator]::FromHtml($hex[$key])}
 }else{
  $script:palette=@{Base=$sc::Control;Nav=$sc::Control;Surface=$sc::Window;Alt=$sc::Window;Header=$sc::Control;Text=$sc::WindowText;Line=$sc::GrayText;Selection=$sc::Highlight;SelectionText=$sc::HighlightText;Hover=$sc::ControlLight}
 }
 $p=$script:palette
  $voicePanel.ApplyTheme($p.Base,$p.Surface,$p.Text,$p.Selection,$p.SelectionText,$p.Line,$p.Hover)
 $form.SuspendLayout()
 try {
  foreach($control in @($form,$layout,$body,$stack,$bar,$head,$msg)){
   $control.BackColor=$p.Base;$control.ForeColor=$p.Text
  }
  foreach($control in @($nav,$navTitle,$trayHint,$exitButton)){$control.BackColor=$p.Nav;$control.ForeColor=$p.Text}
  $search.BackColor=$p.Surface;$search.ForeColor=$p.Text
  foreach($c in @($searchShell,$searchLabel)){$c.BackColor=$p.Surface;$c.ForeColor=$p.Text}
  foreach($g in @($grid,$mg)){
   $g.BackgroundColor=$p.Base;$g.GridColor=$p.Line;$g.EnableHeadersVisualStyles=$false
   $g.DefaultCellStyle.BackColor=$p.Surface;$g.DefaultCellStyle.ForeColor=$p.Text
   $g.DefaultCellStyle.SelectionBackColor=$p.Selection;$g.DefaultCellStyle.SelectionForeColor=$p.SelectionText
   $g.AlternatingRowsDefaultCellStyle.BackColor=$p.Alt;$g.AlternatingRowsDefaultCellStyle.ForeColor=$p.Text
   $g.ColumnHeadersDefaultCellStyle.BackColor=$p.Header;$g.ColumnHeadersDefaultCellStyle.ForeColor=$p.Text
   $g.ColumnHeadersDefaultCellStyle.SelectionBackColor=$p.Header;$g.ColumnHeadersDefaultCellStyle.SelectionForeColor=$p.Text
   $g.Invalidate()
  }
  foreach($control in @($headerPanel,$metrics,$empty,$sub)){$control.BackColor=$p.Base;$control.ForeColor=$p.Text}
 foreach($control in @($detail,$selectionTitle,$selectionMeta)){$control.BackColor=$p.Surface;$control.ForeColor=$p.Text}
 foreach($card in $script:stats.Values){
  foreach($c in @($card.Panel,$card.Number,$card.Hint)){$c.BackColor=$p.Surface;$c.ForeColor=$p.Text}
 }
 foreach($b in $bar.Controls){
   $b.FlatStyle='Flat';$b.FlatAppearance.BorderColor=$p.Line
   $b.BackColor=$p.Surface;$b.ForeColor=$p.Text
   $b.FlatAppearance.MouseOverBackColor=$p.Hover
   $b.FlatAppearance.MouseDownBackColor=$p.Selection
  }
  $exitButton.FlatAppearance.BorderColor=$p.Line
  $exitButton.FlatAppearance.MouseOverBackColor=$p.Hover
  Set-NavTheme
  if($form.IsHandleCreated){try{[LocalThemeCaption]::Apply($form.Handle,($mode -eq 'Dark'))}catch{}}
 }finally{$form.ResumeLayout()}
}
function Set-View([string]$view){
 if(-not $script:catalog){return}
 $script:mode=$view;$head.Text=$view
 $mcp=($view -eq 'MCP inventory');$isVoice=($view -eq 'Voice Switch')
 $grid.Visible=(-not $mcp -and -not $isVoice);$mg.Visible=$mcp;$searchShell.Visible=(-not $mcp -and -not $isVoice)
 $voicePanel.Visible=$isVoice;$bar.Visible=(-not $isVoice)
 $body.RowStyles[5].Height=if($isVoice){0}else{50}
 if($isVoice){$voicePanel.BringToFront();$empty.Visible=$false}
 $metrics.Visible=($view -eq 'Overview')
 $body.RowStyles[1].Height=if($view -eq 'Overview'){70}else{0}
 $body.RowStyles[2].Height=if($mcp -or $isVoice){0}else{42}
 $head.Text=switch($view){'Installed'{'Installed tools'};'Discover'{'Discover tools'};default{$view}}
 $sub.Text=switch($view){
  'Installed'{'Start entries and Windows installation records.'}
  'Discover'{'Browse the curated directory and open a trusted download source.'}
  'MCP inventory'{'Configured MCP servers from user-level Codex and OpenCode files.'}
  'Voice Switch'{'Switch between ChatGPT and Discord without changing Windows audio.'}
  default{'Your AI tools on this PC, with verified running state and quick controls.'}
 }
 Set-NavTheme
 Refresh-Apps $script:processes
 if(-not $script:pending){$msg.Text=switch($view){
  'Discover' {'Curated directory. Open a known vendor page or search the Store. Nothing installs automatically.'}
  'Installed' {'From Start or Windows installation records. Running state is separate.'}
  'MCP inventory' {'Configured names only; no connection or health check.'}
  'Voice Switch' {'Shortcuts remain active in the notification area. Use Quit AI Control Center to stop.'}
  default {'Choose an app to launch or safely restart. Unknown means no process match was verified.'}
 }}
}
function Refresh-Apps($processes) {
 $script:processes=$processes
 foreach($a in $script:catalog){$a.Install=Get-InstallState $a.Discovery $a.Registered (@($processes[$a.Name]).Count)}
 $list=@($script:catalog | Where-Object {Get-ViewMatch $_ $script:mode $search.Text.Trim()})
 $old=Selected
 $statsValues=@{
  'Installed'=@($script:catalog|Where-Object Install -eq 'Installed').Count
  'Running now'=@($script:catalog|Where-Object {$processes[$_.Name].Count -gt 0}).Count
  'Not detected'=@($script:catalog|Where-Object Install -eq 'Not detected').Count
 }
 foreach($key in $statsValues.Keys){
  $value=[string]$statsValues[$key]
  if($script:stats[$key].Number.Text -ne $value){$script:stats[$key].Number.Text=$value}
 }
 $empty.Visible=($script:mode -in @('Overview','Installed','Discover') -and $list.Count -eq 0)
 $signature=($list.Name -join '|')
 if($grid.Tag -cne $signature){
  $grid.Rows.Clear()
  foreach($a in $list){[void]$grid.Rows.Add($a.Name,$a.Group,'','','')}
  $grid.Tag=$signature
  if($old){foreach($row in $grid.Rows){if($row.Cells[0].Value -eq $old.Name){$row.Selected=$true;break}}}
 }
 for($i=0;$i -lt $list.Count;$i++){
  $a=$list[$i]
  if($grid.Rows[$i].Cells[2].Value -cne $a.Install){$grid.Rows[$i].Cells[2].Value=$a.Install}
  $runtime=if($processes[$a.Name].Count){'Running'}else{'Not verified'}
  if($grid.Rows[$i].Cells[3].Value -cne $runtime){$grid.Rows[$i].Cells[3].Value=$runtime}
  $version=if($a.Version){$a.Version}else{'Unknown'}
  if($grid.Rows[$i].Cells[4].Value -cne $version){$grid.Rows[$i].Cells[4].Value=$version}
 }
 Update-Buttons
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
  $processSnapshot=Get-Processes
  $p=@($processSnapshot[$a.Name]|Where-Object {$_.Id -eq $w[0].Id -and $_.StartTime -eq $w[0].StartTime -and $_.MainWindowHandle -ne 0})
  if($p.Count -ne 1 -or -not $p[0].CloseMainWindow()){$msg.Text='Could not confirm a polite close request.';return}
  $script:pending=@{App=$a;Restart=$restart;Phase='Closing';Until=[DateTime]::UtcNow.AddSeconds(15);Ids=@($processSnapshot[$a.Name] | ForEach-Object Id)}
  $msg.Text='Waiting for the verified process to exit...'
 }catch{$msg.Text='The app could not be closed. Nothing was force-stopped.'}
}
$refresh=Add-Button 'Refresh inventory' {try{Refresh-Both;$msg.Text='Refreshed.'}catch{$msg.Text='Could not refresh Windows inventory.'}}
$launch=Add-Button 'Launch' {
 if($script:pending){return}
 $a=Selected;if($a){try{Start-App $a;$msg.Text='Launch requested; check process status to confirm.'}catch{$msg.Text='No usable Start entry.'}}
}
$quit=Add-Button 'Quit app' {Request-Close $false}
$restart=Add-Button 'Restart app' {Request-Close $true}
$source=Add-Button 'Vendor page' {
 $a=Selected;if($a -and $a.Url){try{Start-Process $a.Url}catch{$msg.Text='Could not open the vendor page.'}}
}
$store=Add-Button 'Store search' {
 $a=Selected;if(-not $a){return}
 try{
  Start-Process ('ms-windows-store://search/?query='+[Uri]::EscapeDataString($a.Name))
  $msg.Text='Opened Microsoft Store search only. Verify the publisher; not every tool is listed.'
 }catch{$msg.Text='Microsoft Store could not open. Use the vendor''s official installer.'}
}
$search.Add_TextChanged({if($script:catalog){Refresh-Apps $script:processes}})
$form.KeyPreview=$true
$form.Add_KeyDown({param($sender,$e)
 if($e.Control -and $e.KeyCode -eq 'F' -and $script:mode -in @('Overview','Installed','Discover')){
  [void]$search.Focus();$search.SelectAll();$e.SuppressKeyPress=$true
 }
})
$grid.Add_SelectionChanged({Update-Buttons})
$timer=[Windows.Forms.Timer]::new();$timer.Interval=3000
$timer.Add_Tick({
 try{
  if(-not $form.Visible -and -not $script:pending){return}
  Apply-AppTheme
  if($script:mode -eq 'Voice Switch' -and -not $script:pending){return}
  $ps=Get-Processes
  if($script:pending){
   $o=$script:pending
   $found=($ps[$o.App.Name].Count -gt 0)
   if($o.Phase -eq 'Closing'){
    # If a previously verified PID still exists but its identity becomes unreadable, wait rather than relaunch.
    foreach($oldId in $o.Ids){if(Get-Process -Id $oldId -ErrorAction SilentlyContinue){$found=$true;break}}
   }
   $decision=Get-Decision $o.Phase $found ([DateTime]::UtcNow -ge $o.Until) $o.Restart
   switch($decision){
    Launch {try{Start-App $o.App;$o.Phase='Launching';$o.Until=[DateTime]::UtcNow.AddSeconds(15);$msg.Text='Relaunch requested; verifying...'}catch{$script:pending=$null;$msg.Text='App exited, but Windows did not accept relaunch.'}}
    QuitConfirmed {$script:pending=$null;$msg.Text='No verified app process remains.'}
    RestartConfirmed {$script:pending=$null;$msg.Text='Restart verified.'}
    TimedOut {$script:pending=$null;$msg.Text=if($o.Phase -eq 'Closing'){'Still running. Use the app menu or tray; nothing was forced.'}else{'Launch requested but not verified.'}}
   }
  }
  Refresh-Apps $ps
 }catch{$msg.Text='Could not verify process state.'}
})
$tray=[VoiceSwitch.TrayHost]::new($form,$voicePanel,$instance,[bool]$UiSmoke)
$tray.Add_VoiceRequested({Set-View 'Voice Switch'})
$trayHint=[Windows.Forms.Label]::new();$trayHint.Width=158;$trayHint.Height=54;$trayHint.Text="Minimize or close to tray";$trayHint.Margin=[Windows.Forms.Padding]::new(7,18,0,0)
$nav.Controls.Add($trayHint)
$exitButton=[Windows.Forms.Button]::new();$exitButton.Text='Quit AI Control Center';$exitButton.Width=160;$exitButton.Height=38;$exitButton.FlatStyle='Flat';$exitButton.Add_Click({$tray.Quit()});$nav.Controls.Add($exitButton)
$form.Add_Shown({if($UiSmoke){return};try{Apply-AppTheme -Force;Refresh-Both;Set-View 'Overview'}catch{$msg.Text='Windows inventory unavailable.'};$timer.Start();$voicePanel.Start()})
$form.Add_FormClosed({$timer.Stop();$timer.Dispose();$voicePanel.Stop();$tray.Dispose();if($instance){$instance.Dispose()}})
if($UiSmoke){
 Apply-AppTheme 'Dark'
 if($grid.DefaultCellStyle.BackColor.ToArgb() -ne -13882324 -or $search.BackColor -ne $script:palette.Surface){throw 'Dark colors missing'}
 Set-NavTheme
 Apply-AppTheme 'Light'
 if($grid.DefaultCellStyle.BackColor -ne [Drawing.SystemColors]::Window){throw 'Light system colors missing'}
 Apply-AppTheme 'Contrast'
 if($mg.DefaultCellStyle.SelectionBackColor -ne [Drawing.SystemColors]::Highlight){throw 'Contrast system colors missing'}
 Apply-AppTheme -Force
 "Theme checks passed; Windows app theme selected: $script:currentTheme"
 Refresh-Both
 if($grid.Rows.Count -ne $directory.Count -or $mg.Rows.Count -lt 1){throw 'UI population failed.'}
 Set-View 'Overview'
 if([int]$script:stats['Installed'].Number.Text -ne @($script:catalog|Where-Object Install -eq 'Installed').Count){throw 'Bad summary count'}
 Set-View 'Installed'
 if($grid.Rows.Count -ne @($script:catalog|Where-Object Install -eq 'Installed').Count){throw 'Installed filtering failed'}
 Set-View 'Discover'
 if($launch.Enabled -or $restart.Enabled -or $quit.Enabled){throw 'Discover must not offer runtime actions'}
 $search.Text='not a real package name'
 if($grid.Rows.Count -ne 0 -or $launch.Enabled){throw 'Empty search or action guard failed'}
 $search.Clear()
 Set-View 'MCP inventory'
 if($launch.Enabled -or $restart.Enabled -or $script:mode -ne 'MCP inventory'){throw 'Wrong MCP controls'}
 $script:smokeError=$null;$script:smokeStage=0
 $smokeTimer=[Windows.Forms.Timer]::new();$smokeTimer.Interval=200
 $smokeTimer.Add_Tick({
  try{
   switch($script:smokeStage){
    0 {Set-View 'Overview';$form.PerformLayout();$overviewBmp=[Drawing.Bitmap]::new($form.Width,$form.Height);$form.DrawToBitmap($overviewBmp,[Drawing.Rectangle]::new(0,0,$form.Width,$form.Height));$overviewBmp.Save((Join-Path $env:TEMP 'ai-control-center-overview-preview.png'));$overviewBmp.Dispose();Set-View 'Voice Switch';if(-not $voicePanel.Visible -or $grid.Visible -or $launch.Visible -or $bar.Visible){throw 'Integrated voice view incorrect'}; $voicePanel.TestArm();if(-not $voicePanel.Armed){throw 'Test registration failed'}; $form.PerformLayout();$bmp=[Drawing.Bitmap]::new($form.Width,$form.Height);$form.DrawToBitmap($bmp,[Drawing.Rectangle]::new(0,0,$form.Width,$form.Height));$bmp.Save((Join-Path $env:TEMP 'ai-control-center-voice-preview.png'));$bmp.Dispose();$form.WindowState='Minimized'}
    1 {if(-not $tray.Hidden -or -not $voicePanel.Armed){throw 'Minimize-to-tray disabled shortcuts'};$voicePanel.TestSwap()}
    2 {if($voicePanel.StatusText -ne 'Discord only'){throw 'Hidden voice routing failed'};$tray.Restore()}
    3 {if(-not $form.Visible -or -not $form.ShowInTaskbar){throw 'Tray restore failed'};$form.Close()}
    4 {if(-not $tray.Hidden -or -not $voicePanel.Armed){throw 'Close-to-tray disabled shortcuts'};$tray.Restore()}
    5 {$smokeTimer.Stop();$tray.Quit();if($voicePanel.Armed){throw 'Explicit quit did not disable shortcuts'}}
   }
   $script:smokeStage++
  }catch{$script:smokeError=$_.Exception.Message;$smokeTimer.Stop();$tray.Quit()}
 })
 $smokeTimer.Start()
 [Windows.Forms.Application]::Run($form)
 $smokeTimer.Dispose()
 if($script:smokeError){throw $script:smokeError}
 if($script:smokeStage -ne 6){throw 'Message loop stopped before explicit quit'}
 'Five views, theme, filtering, hidden routing, tray restore, close-to-tray and explicit quit passed.'
 if($NativeHotkeySmoke){'Native Windows shortcut registration and release passed (fake microphones).'}
 return
}
[Windows.Forms.Application]::Run($form)
