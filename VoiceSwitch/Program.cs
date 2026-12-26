using System;
using System.IO;
using System.Text.Json;
using System.Threading;
using System.Windows.Forms;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Linq;
using System.Collections.Generic;
namespace VoiceSwitch;
internal record Chord(int Key,uint Modifiers){
    public const uint Alt=1,Control=2,Shift=4,Win=8,NoRepeat=0x4000;
    public static Chord DefaultSwap=new(0x78,Control|Alt),DefaultHold=new(0x79,Control|Alt);
    public bool Valid => Key>=1&&Key<=254&&(Modifiers&~15u)==0&&(Modifiers!=0||Key>=0x70&&Key<=0x87);
    public bool Reserved => Key==0x7A&&Modifiers==(Control|Alt);
    public string Label()=>string.Join("+",new[]{(Modifiers&Control)!=0?"Ctrl":"",(Modifiers&Shift)!=0?"Shift":"",(Modifiers&Alt)!=0?"Alt":"",(Modifiers&Win)!=0?"Win":"",((Keys)Key).ToString()}.Where(s=>s.Length>0));
    public bool IsDown(Func<int,bool> down)=>down(Key)&&((Modifiers&Control)==0||down(0x11))&&((Modifiers&Shift)==0||down(0x10))&&((Modifiers&Alt)==0||down(0x12))&&((Modifiers&Win)==0||down(0x5B)||down(0x5C));
}
internal record Prefs(Chord Swap,Chord Hold){
    public static Prefs Default=new(Chord.DefaultSwap,Chord.DefaultHold);
    public bool Enabled {get;init;} = true;
    public bool Valid=>Swap!=null&&Hold!=null&&Swap.Valid&&Hold.Valid&&!Swap.Reserved&&!Hold.Reserved&&Swap!=Hold;
    public static Prefs Parse(string text){
        try{
            using var d=JsonDocument.Parse(text);
            if(d.RootElement.TryGetProperty("Swap",out var s)&&s.ValueKind==JsonValueKind.Number&&d.RootElement.TryGetProperty("Hold",out var h)&&h.ValueKind==JsonValueKind.Number){
                int a=s.GetInt32(),b=h.GetInt32();
                if(a is >=1 and <=12&&b is >=1 and <=12){var legacy=new Prefs(new(0x6F+a,3),new(0x6F+b,3));if(legacy.Valid)return legacy;}
                return Default;
            }
            var p=JsonSerializer.Deserialize<Prefs>(text);if(p!=null&&p.Valid)return p;
        }catch{}
        return Default;
    }
}
internal sealed class ChordEditor:FlowLayoutPanel{
    private readonly CheckBox ctrl=new(){Text="Ctrl",AutoSize=true},shift=new(){Text="Shift",AutoSize=true},alt=new(){Text="Alt",AutoSize=true},win=new(){Text="Win",AutoSize=true};
    private readonly ComboBox key=new(){DropDownStyle=ComboBoxStyle.DropDownList,Width=140};
    private readonly FlowLayoutPanel modifiers=new(){AutoSize=true,FlowDirection=FlowDirection.LeftToRight,WrapContents=false};
    private readonly Label summary=new(){AutoSize=true,Font=new Font("Segoe UI Semibold",13),Visible=false,Padding=new Padding(3,3,0,2)};
    private record KeyOption(int Value,string Label){public override string ToString()=>Label;}
    public ChordEditor(string title,Chord c){
        AutoSize=true;FlowDirection=FlowDirection.TopDown;WrapContents=false;Margin=new Padding(0,4,0,8);
        Controls.Add(new Label{Text=title,Font=new Font("Segoe UI Semibold",10),AutoSize=true});

        foreach(var box in new[]{ctrl,shift,alt,win})modifiers.Controls.Add(box);
        modifiers.Controls.Add(key);Controls.Add(modifiers);Controls.Add(summary);
        for(int k=0x41;k<=0x5A;k++)key.Items.Add(new KeyOption(k,((char)k).ToString()));
        for(int k=0x30;k<=0x39;k++)key.Items.Add(new KeyOption(k,((char)k).ToString()));
        for(int k=0x70;k<=0x87;k++)key.Items.Add(new KeyOption(k,"F"+(k-0x6F)));
        for(int k=0x60;k<=0x69;k++)key.Items.Add(new KeyOption(k,"Num "+(k-0x60)));
        foreach(var k in new[]{Keys.Space,Keys.Tab,Keys.Enter,Keys.Escape,Keys.Back,Keys.Insert,Keys.Delete,Keys.Home,Keys.End,Keys.PageUp,Keys.PageDown,Keys.Left,Keys.Right,Keys.Up,Keys.Down,Keys.OemMinus,Keys.Oemplus,Keys.Oemcomma,Keys.OemPeriod,Keys.OemQuestion,Keys.OemQuotes,Keys.OemSemicolon,Keys.OemOpenBrackets,Keys.OemCloseBrackets,Keys.OemPipe,Keys.Oemtilde,Keys.Add,Keys.Subtract,Keys.Multiply,Keys.Divide,Keys.Decimal})
            key.Items.Add(new KeyOption((int)k,k.ToString()));
        Set(c);
    }
    public void SetEditing(bool editing){summary.Text=Value.Label();summary.Visible=!editing;modifiers.Visible=editing;}
    public Chord Value=>new((key.SelectedItem as KeyOption)?.Value??0,(ctrl.Checked?Chord.Control:0)|(alt.Checked?Chord.Alt:0)|(shift.Checked?Chord.Shift:0)|(win.Checked?Chord.Win:0));
    public void Set(Chord c){
        ctrl.Checked=(c.Modifiers&Chord.Control)!=0;alt.Checked=(c.Modifiers&Chord.Alt)!=0;shift.Checked=(c.Modifiers&Chord.Shift)!=0;win.Checked=(c.Modifiers&Chord.Win)!=0;
        var k=key.Items.Cast<KeyOption>().FirstOrDefault(o=>o.Value==c.Key);key.SelectedItem=k??key.Items.Cast<KeyOption>().First(o=>o.Value==Chord.DefaultSwap.Key);
    }
}
internal static class Program {
    [STAThread] static void Main(string[] args){
        try{
            if(Array.Exists(args,x=>x=="--self-test")){
                RouteTests.Run();
                void Check(bool b,string n){if(!b)throw new Exception(n);}
                Check(Prefs.Parse("{\"Swap\":9,\"Hold\":10}")==Prefs.Default,"legacy prefs");
                var custom=new Prefs(new(0x41,Chord.Control|Chord.Shift),new(0x42,Chord.Win|Chord.Alt));
                Check(custom.Valid&&Prefs.Parse(JsonSerializer.Serialize(custom))==custom,"custom save round trip");
                Check(!new Chord(0x41,0).Valid,"bare letter protected");
                Check(new Chord(0x70,0).Valid,"bare function key");
                Check(new Chord(0x7A,3).Reserved&&!new Chord(0x7A,6).Reserved,"existing F11 chord only");
                Check(!new Prefs(custom.Swap,custom.Swap).Valid,"duplicate rejected");
                Check(custom.Swap.IsDown(k=>k==0x41||k==0x10||k==0x11),"hold custom modifiers");
                Check(!custom.Swap.IsDown(k=>k==0x41||k==0x10),"release missing modifier");
                Check(custom.Hold.IsDown(k=>k==0x42||k==0x12||k==0x5C),"right Win recognized");
                Console.WriteLine("9 shortcut checks passed.");return;
            }
            if(Array.Exists(args,x=>x=="--inspect")){Console.WriteLine(new NativeControls().Read().State.Label);return;}
            using var mutex=new Mutex(true,"Local\\JarvisVoiceSwitchStandalone",out bool first);
            if(!first){MessageBox.Show("Voice Switch is already running. Open it from the taskbar.","Voice Switch");return;}
            Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
            using var form=new SwitchForm(Array.Exists(args,x=>x=="--arm"));
            Application.Run(form);
        }catch(Exception e){Console.Error.WriteLine(e.Message);Environment.ExitCode=1;}
    }
}

public sealed class VoicePanel : UserControl {
    [DllImport("user32.dll",SetLastError=true)] static extern bool RegisterHotKey(IntPtr hwnd,int id,uint mods,uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hwnd,int id);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd,uint message,IntPtr wParam,IntPtr lParam);
    private sealed class HotkeyWindow : NativeWindow, IDisposable {
        private readonly Action<int> receive;
        public HotkeyWindow(Action<int> receive) {
            this.receive=receive;
            CreateHandle(new CreateParams{Caption="AI Control Center voice shortcuts",Parent=new IntPtr(-3)});
        }
        protected override void WndProc(ref Message m) {
            if(m.Msg==0x0312){receive(m.WParam.ToInt32());return;}
            base.WndProc(ref m);
        }
        public void Dispose(){if(Handle!=IntPtr.Zero)DestroyHandle();}
    }
    private readonly Router route;
    private readonly System.Windows.Forms.Timer releaseTimer=new(){Interval=35};
    private readonly ChordEditor swap,hold;
    private readonly Label status=new(){AutoSize=false,Dock=DockStyle.Top,Height=44,Text="Shortcuts are disabled."};
    private readonly Label state=new(){AutoSize=false,Dock=DockStyle.Top,Height=33,Font=new Font("Segoe UI Semibold",14),Text="Ready to configure"};
    private readonly Button enable=new(){Text="Enable shortcuts",AutoSize=true};
    private readonly string settings;
    private readonly bool testMode;
    private readonly bool nativeTest;
    private HotkeyWindow? hotkeys;
    private Mutex? mutex;
    private bool mutexOwned,armed,busy,stopped;
    private Chord swapChord=Chord.DefaultSwap,holdChord=Chord.DefaultHold;
    private Color baseColor,surfaceColor,textColor,accentColor,accentText,lineColor,hoverColor;
    private readonly List<Control> cards=new();
    public bool Armed=>armed;
    public string ShortcutStatus=>armed?swapChord.Label()+" / "+holdChord.Label():"Voice shortcuts disabled";
    public event EventHandler? StatusChanged;
    public VoicePanel():this(new NativeControls(),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WindowsAIControlCenter","VoiceSwitch.json"),false){}
    private VoicePanel(IControls controls,string settings,bool testMode,bool nativeTest=false){
        route=new(controls);this.settings=settings;this.testMode=testMode;this.nativeTest=nativeTest;
        Dock=DockStyle.Fill;Font=new Font("Segoe UI",10);AutoScroll=true;
        var panel=new TableLayoutPanel{Dock=DockStyle.Top,AutoSize=true,AutoSizeMode=AutoSizeMode.GrowAndShrink,ColumnCount=1,Padding=new Padding(0,0,12,4)};
        panel.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));Controls.Add(panel);
        var prefs=Prefs.Default;try{prefs=Prefs.Parse(File.ReadAllText(settings));}catch{}
        swap=new("Swap active microphone",prefs.Swap);hold=new("Hold to talk to the other app",prefs.Hold);
        var current=Card(panel,"VOICE SWITCH STATUS");
        status.Padding=new Padding(0,4,0,0);current.Controls.Add(status);current.Controls.Add(state);
        var keys=Card(panel,"KEYBOARD SHORTCUTS");
        var editors=new FlowLayoutPanel{Dock=DockStyle.Top,AutoSize=true,FlowDirection=FlowDirection.TopDown,WrapContents=false};
        editors.Controls.Add(swap);editors.Controls.Add(hold);keys.Controls.Add(editors);
        var actions=Card(panel,"CONTROLS");
        var buttons=new FlowLayoutPanel{Dock=DockStyle.Top,AutoSize=true,FlowDirection=FlowDirection.LeftToRight,WrapContents=true};
        var check=new Button{Text="Check microphones",AutoSize=true};var reset=new Button{Text="Reset defaults",AutoSize=true};
        enable.MinimumSize=check.MinimumSize=reset.MinimumSize=new Size(115,36);
        buttons.Controls.Add(enable);buttons.Controls.Add(check);buttons.Controls.Add(reset);actions.Controls.Add(buttons);
        var hint=new Label{Text="Disable shortcuts to edit, then enable to save. Both apps' normal mute buttons still work. Minimize or close the dashboard to keep shortcuts running in the tray; choose Quit AI Control Center to stop. Confirm the apps' mute indicators before private speech.",Dock=DockStyle.Top,Height=64,Padding=new Padding(0,10,0,0)};
        actions.Controls.Add(hint);hint.BringToFront();
        enable.Click+=(s,e)=>{if(armed)Disarm(true);else Arm(true);};
        reset.Click+=(s,e)=>{if(armed)Disarm(true);swap.Set(Chord.DefaultSwap);hold.Set(Chord.DefaultHold);SetStatus("Defaults selected. Enable to save.");};
        check.Click+=(s,e)=>Run(()=>route.Read().State.Label,false);
        releaseTimer.Tick+=(s,e)=>{if(route.Holding&&!holdChord.IsDown(Down))Run(route.Release);};
        state.Text=prefs.Enabled?"Shortcuts ready":"Shortcuts disabled";
        SetStatus(prefs.Enabled?"Enable on launch; no microphone change until a shortcut is pressed.":"Shortcuts are disabled. Enable when you are ready.");
    }
    private Panel Card(TableLayoutPanel parent,string title){
        var card=new Panel{Dock=DockStyle.Top,AutoSize=true,AutoSizeMode=AutoSizeMode.GrowAndShrink,Padding=new Padding(16,14,16,14),Margin=new Padding(0,0,0,12)};
        var header=new Label{Text=title,Dock=DockStyle.Top,Height=28,Font=new Font("Segoe UI Semibold",9)};
        card.Controls.Add(header);parent.Controls.Add(card,0,parent.RowCount++);cards.Add(card);
        card.ControlAdded+=(s,e)=>header.SendToBack();return card;
    }
    public void ApplyTheme(Color background,Color surface,Color text,Color accent,Color selectedText,Color line,Color hover){
        baseColor=background;surfaceColor=surface;textColor=text;accentColor=accent;accentText=selectedText;lineColor=line;hoverColor=hover;
        PaintControls(this,background);
    }
    private void PaintControls(Control c,Color inherited){
        var back=cards.Contains(c)?surfaceColor:inherited;
        c.BackColor=back;c.ForeColor=textColor;
        if(c is Button b){
            b.FlatStyle=FlatStyle.Flat;b.FlatAppearance.BorderColor=lineColor;b.FlatAppearance.MouseOverBackColor=hoverColor;
            b.BackColor=b==enable?accentColor:surfaceColor;b.ForeColor=b==enable?accentText:textColor;
        }
        if(c is ComboBox cb){cb.FlatStyle=FlatStyle.Flat;cb.BackColor=surfaceColor;}
        foreach(Control child in c.Controls)PaintControls(child,back);
    }
    private void SetStatus(string message){
        status.Text=message;state.Text=armed?"Shortcuts enabled":"Shortcuts disabled";StatusChanged?.Invoke(this,EventArgs.Empty);
    }
    private static bool Down(int key)=>(GetAsyncKeyState(key)&0x8000)!=0;
    public void Start(){
        if(stopped||testMode)return;
        var prefs=Prefs.Default;try{prefs=Prefs.Parse(File.ReadAllText(settings));}catch{}
        if(prefs.Enabled)Arm(false);
    }
    private void Save(Prefs candidate){
        if(testMode)return;
        Directory.CreateDirectory(Path.GetDirectoryName(settings)!);
        var temp=settings+".tmp";
        File.WriteAllText(temp,JsonSerializer.Serialize(candidate));
        File.Move(temp,settings,true);
    }
    private void Arm(bool explicitEnable){
        if(armed||stopped)return;
        var candidate=new Prefs(swap.Value,hold.Value);
        if(candidate.Swap==candidate.Hold){SetStatus("Choose two different shortcuts.");return;}
        if(candidate.Swap.Reserved||candidate.Hold.Reserved){SetStatus("Ctrl+Alt+F11 is reserved for audio scenes.");return;}
        if(!candidate.Valid){SetStatus("Choose a modifier for typing keys; bare function keys are allowed.");return;}
        swapChord=candidate.Swap;holdChord=candidate.Hold;
        if(testMode&&!nativeTest){armed=true;}else{
            mutex??=new Mutex(false,"Local\\JarvisVoiceSwitch");
            try{mutexOwned=mutex.WaitOne(0);}catch(AbandonedMutexException){mutexOwned=true;}
            if(!mutexOwned){SetStatus("Another Voice Switch is running. Quit the old switcher first, then enable here.");return;}
            hotkeys=new HotkeyWindow(ReceiveHotkey);
            if(!RegisterHotKey(hotkeys.Handle,1,swapChord.Modifiers|Chord.NoRepeat,(uint)swapChord.Key)){ReleaseRegistration();SetStatus("Swap shortcut is already in use. Choose another.");return;}
            if(!RegisterHotKey(hotkeys.Handle,2,holdChord.Modifiers|Chord.NoRepeat,(uint)holdChord.Key)){ReleaseRegistration();SetStatus("Hold shortcut is already in use. Choose another.");return;}
            armed=true;
        }
        swap.SetEditing(false);hold.SetEditing(false);enable.Text="Disable shortcuts";releaseTimer.Start();
        if(explicitEnable)try{Save(candidate);}catch{SetStatus("Shortcuts enabled, but preferences could not be saved.");return;}
        SetStatus("Armed: "+swapChord.Label()+" / "+holdChord.Label()+". Check microphones to see the current route.");
    }
    private void ReleaseRegistration(){
        if(hotkeys!=null){UnregisterHotKey(hotkeys.Handle,1);UnregisterHotKey(hotkeys.Handle,2);hotkeys.Dispose();hotkeys=null;}
        if(mutexOwned){mutex!.ReleaseMutex();mutexOwned=false;}
    }
    private void Disarm(bool persist){
        releaseTimer.Stop();ReleaseRegistration();
        bool wasHolding=route.Holding;
        if(wasHolding)Run(route.Release);
        armed=false;swap.SetEditing(true);hold.SetEditing(true);enable.Text="Enable shortcuts";
        if(persist)try{Save(new Prefs(swapChord,holdChord){Enabled=false});}catch{SetStatus("Shortcuts disabled, but preferences could not be saved.");return;}
        SetStatus(wasHolding?status.Text:"Shortcuts disabled.");
    }
    public void Stop(){if(stopped)return;stopped=true;Disarm(false);}
    private void Run(Func<string> action,bool audible=true){
        if(busy)return;busy=true;
        try{SetStatus(action());}catch(Exception ex){SetStatus(ex.Message+" Check app mute buttons if needed.");if(audible)System.Media.SystemSounds.Exclamation.Play();}
        finally{busy=false;}
    }
    private void ReceiveHotkey(int id){
        if(!armed||busy)return;
        if(id==1)Run(()=>route.Swap().Label);
        if(id==2&&!route.Holding&&holdChord.IsDown(Down)){
            Run(()=> "Temporary: "+route.Hold().Label);
            if(route.Holding&&!holdChord.IsDown(Down))Run(route.Release);
        }
    }
    protected override void Dispose(bool disposing){if(disposing){Stop();releaseTimer.Dispose();mutex?.Dispose();}base.Dispose(disposing);}
    public static VoicePanel CreateTestPanel(bool native=false)=>new(new FakeControls(Pair.Chat),"",true,native);
    public void TestArm(){if(testMode)Arm(false);}
    public void TestSwap(){if(!testMode)return;if(nativeTest){if(hotkeys==null||!PostMessage(hotkeys.Handle,0x0312,new IntPtr(1),IntPtr.Zero))throw new InvalidOperationException("Test message could not be queued.");}else ReceiveHotkey(1);}
    public string StatusText=>status.Text;
}
internal sealed class SwitchForm:Form{
    private readonly VoicePanel panel=new();
    public SwitchForm(bool autoArm){
        Text="AI Control Center | Voice Switch";Size=new Size(680,610);MinimumSize=new Size(560,460);
        StartPosition=FormStartPosition.CenterScreen;Controls.Add(panel);
        Shown+=(s,e)=>{if(autoArm)panel.Start();};FormClosing+=(s,e)=>panel.Stop();
    }
}
