using System;
using System.IO;
using System.Text.Json;
using System.Threading;
using System.Windows.Forms;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Linq;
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
    private record KeyOption(int Value,string Label){public override string ToString()=>Label;}
    public ChordEditor(string title,Chord c){
        AutoSize=true;FlowDirection=FlowDirection.TopDown;WrapContents=false;Margin=new Padding(0,4,0,8);
        Controls.Add(new Label{Text=title,Font=new Font("Segoe UI Semibold",10),AutoSize=true});
        var modifiers=new FlowLayoutPanel{AutoSize=true,FlowDirection=FlowDirection.LeftToRight,WrapContents=false};
        foreach(var box in new[]{ctrl,shift,alt,win})modifiers.Controls.Add(box);
        modifiers.Controls.Add(key);Controls.Add(modifiers);
        for(int k=0x41;k<=0x5A;k++)key.Items.Add(new KeyOption(k,((char)k).ToString()));
        for(int k=0x30;k<=0x39;k++)key.Items.Add(new KeyOption(k,((char)k).ToString()));
        for(int k=0x70;k<=0x87;k++)key.Items.Add(new KeyOption(k,"F"+(k-0x6F)));
        for(int k=0x60;k<=0x69;k++)key.Items.Add(new KeyOption(k,"Num "+(k-0x60)));
        foreach(var k in new[]{Keys.Space,Keys.Tab,Keys.Enter,Keys.Escape,Keys.Back,Keys.Insert,Keys.Delete,Keys.Home,Keys.End,Keys.PageUp,Keys.PageDown,Keys.Left,Keys.Right,Keys.Up,Keys.Down,Keys.OemMinus,Keys.Oemplus,Keys.Oemcomma,Keys.OemPeriod,Keys.OemQuestion,Keys.OemQuotes,Keys.OemSemicolon,Keys.OemOpenBrackets,Keys.OemCloseBrackets,Keys.OemPipe,Keys.Oemtilde,Keys.Add,Keys.Subtract,Keys.Multiply,Keys.Divide,Keys.Decimal})
            key.Items.Add(new KeyOption((int)k,k.ToString()));
        Set(c);
    }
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
            using var mutex=new Mutex(true,"Local\\JarvisVoiceSwitch",out bool first);
            if(!first){MessageBox.Show("Voice Switch is already running. Open it from the taskbar.","Voice Switch");return;}
            Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
            using var form=new SwitchForm(Array.Exists(args,x=>x=="--arm"));
            Application.Run(form);
        }catch(Exception e){Console.Error.WriteLine(e.Message);Environment.ExitCode=1;}
    }
}
internal class SwitchForm:Form{
    [DllImport("user32.dll",SetLastError=true)]static extern bool RegisterHotKey(IntPtr hwnd,int id,uint mods,uint key);
    [DllImport("user32.dll")]static extern bool UnregisterHotKey(IntPtr hwnd,int id);
    [DllImport("user32.dll")]static extern short GetAsyncKeyState(int key);
    private readonly Router route=new(new NativeControls());
    private readonly System.Windows.Forms.Timer releaseTimer=new(){Interval=35};
    private readonly ChordEditor swap,hold;
    private readonly Label status=new(){AutoSize=false,Width=520,Height=80,Text="Not armed. Use Check status to inspect both microphones."};
    private readonly Button enable=new(){Text="Enable shortcuts",AutoSize=true};
    private bool armed,busy;
    private Chord swapChord=Chord.DefaultSwap,holdChord=Chord.DefaultHold;
    private readonly string settings=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WindowsAIControlCenter","VoiceSwitch.json");
    public SwitchForm(bool autoArm){
        Text="AI Control Center | Voice Switch";Size=new Size(600,490);MinimumSize=new Size(560,460);StartPosition=FormStartPosition.CenterScreen;Font=new Font("Segoe UI",10);
        var panel=new FlowLayoutPanel{Dock=DockStyle.Fill,FlowDirection=FlowDirection.TopDown,WrapContents=false,Padding=new Padding(20),AutoScroll=true};Controls.Add(panel);
        panel.Controls.Add(new Label{Text="Voice shortcuts",Font=new Font("Segoe UI Semibold",18),AutoSize=true});
        panel.Controls.Add(new Label{Text="Switch the microphones without changing Windows audio or leaving a call.",Width=520,Height=35});
        var prefs=Prefs.Default;try{prefs=Prefs.Parse(File.ReadAllText(settings));}catch{}
        swap=new("Swap active mic",prefs.Swap);hold=new("Hold to other mic",prefs.Hold);
        panel.Controls.Add(swap);panel.Controls.Add(hold);
        var buttons=new FlowLayoutPanel{AutoSize=true,FlowDirection=FlowDirection.LeftToRight};
        var check=new Button{Text="Check status",AutoSize=true};var reset=new Button{Text="Reset defaults",AutoSize=true};
        buttons.Controls.Add(enable);buttons.Controls.Add(check);buttons.Controls.Add(reset);panel.Controls.Add(buttons);
        panel.Controls.Add(status);
        panel.Controls.Add(new Label{Text="Disable to edit shortcuts, then enable to save. Windows may reserve certain chords; avoid other app shortcuts. Minimize to keep shortcuts active; close to disable.",Width=520,Height=65});
        enable.Click+=(s,e)=>{if(armed)Disarm();else Arm();};
        reset.Click+=(s,e)=>{if(armed)Disarm();swap.Set(Chord.DefaultSwap);hold.Set(Chord.DefaultHold);status.Text="Default shortcuts selected. Enable to save.";};
        check.Click+=(s,e)=>Run(()=>route.Read().State.Label);
        releaseTimer.Tick+=(s,e)=>{if(route.Holding&&!holdChord.IsDown(Down))Run(route.Release);};
        Shown+=(s,e)=>{if(autoArm)Arm();};FormClosing+=(s,e)=>Disarm();
    }
    private static bool Down(int key)=>(GetAsyncKeyState(key)&0x8000)!=0;
    private void Arm(){
        if(armed)return;
        var candidate=new Prefs(swap.Value,hold.Value);
        if(candidate.Swap==candidate.Hold){status.Text="Choose two different shortcuts.";return;}
        if(candidate.Swap.Reserved||candidate.Hold.Reserved){status.Text="Ctrl+Alt+F11 is reserved for audio scenes.";return;}
        if(!candidate.Valid){status.Text="Choose a modifier for typing keys; bare function keys are allowed.";return;}
        swapChord=candidate.Swap;holdChord=candidate.Hold;
        if(!RegisterHotKey(Handle,1,swapChord.Modifiers|Chord.NoRepeat,(uint)swapChord.Key)){status.Text="Swap shortcut is unavailable or already in use. Choose another.";return;}
        if(!RegisterHotKey(Handle,2,holdChord.Modifiers|Chord.NoRepeat,(uint)holdChord.Key)){UnregisterHotKey(Handle,1);status.Text="Hold shortcut is unavailable or already in use. Choose another.";return;}
        armed=true;swap.Enabled=hold.Enabled=false;enable.Text="Disable shortcuts";releaseTimer.Start();
        try{Directory.CreateDirectory(Path.GetDirectoryName(settings)!);File.WriteAllText(settings,JsonSerializer.Serialize(candidate));}
        catch{status.Text="Shortcuts armed, but preferences could not be saved.";return;}
        Run(()=>"Armed: "+swapChord.Label()+" / "+holdChord.Label()+". Current: "+route.Read().State.Label);
    }
    private void Disarm(){
        if(!armed)return;
        UnregisterHotKey(Handle,1);UnregisterHotKey(Handle,2);releaseTimer.Stop();
        if(route.Holding)Run(route.Release);
        armed=false;swap.Enabled=hold.Enabled=true;enable.Text="Enable shortcuts";
        if(!status.Text.Contains("Check app mute"))status.Text="Shortcuts disabled. Choose new keys and enable to save.";
    }
    private void Run(Func<string> action){
        if(busy)return;busy=true;
        try{status.Text=action();}catch(Exception ex){status.Text=ex.Message+" Check app mute buttons if needed.";System.Media.SystemSounds.Exclamation.Play();}
        finally{busy=false;}
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==0x0312&&armed&&!busy){
            int id=m.WParam.ToInt32();
            if(id==1)Run(()=>route.Swap().Label);
            if(id==2&&!route.Holding&&holdChord.IsDown(Down)){
                Run(()=> "Temporary: "+route.Hold().Label);
                if(route.Holding&&!holdChord.IsDown(Down))Run(route.Release);
            }
            return;
        }
        base.WndProc(ref m);
    }
    protected override void Dispose(bool disposing){if(disposing)releaseTimer.Dispose();base.Dispose(disposing);}
}