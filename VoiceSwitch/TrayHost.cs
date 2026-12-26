using System;
using System.Drawing;
using System.Threading;
using System.Windows.Forms;
namespace VoiceSwitch;
public sealed class DashboardInstance : IDisposable {
    private readonly Mutex mutex;
    private readonly EventWaitHandle show;
    public bool IsPrimary {get;}
    public DashboardInstance(){
        mutex=new Mutex(true,"Local\\WindowsAIControlCenterDashboard",out bool first);
        show=new EventWaitHandle(false,EventResetMode.AutoReset,"Local\\WindowsAIControlCenterShow");
        IsPrimary=first;if(!first)show.Set();
    }
    public bool ShowRequested()=>IsPrimary&&show.WaitOne(0);
    public void Dispose(){show.Dispose();if(IsPrimary)mutex.ReleaseMutex();mutex.Dispose();}
}
public sealed class TrayHost : IDisposable {
    private readonly Form form;
    private readonly VoicePanel voice;
    private readonly NotifyIcon icon;
    private readonly ContextMenuStrip menu=new();
    private readonly System.Windows.Forms.Timer activation=new(){Interval=250};
    private bool quitting,disposed;
    private FormWindowState restoreState=FormWindowState.Normal;
    private readonly ToolStripMenuItem voiceStatus=new(){Enabled=false};
    public TrayHost(Form form,VoicePanel voice,DashboardInstance? instance,bool testMode){
        this.form=form;this.voice=voice;
        icon=new NotifyIcon{Icon=form.Icon??SystemIcons.Application,Text="AI Control Center",ContextMenuStrip=menu,Visible=!testMode};
        menu.Items.Add("Open AI Control Center",null,(s,e)=>Restore());
        menu.Items.Add("Voice Switch",null,(s,e)=>{Restore();VoiceRequested?.Invoke(this,EventArgs.Empty);});
        menu.Items.Add(voiceStatus);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Quit AI Control Center",null,(s,e)=>Quit());
        icon.DoubleClick+=(s,e)=>Restore();
        voice.StatusChanged+=(s,e)=>UpdateTooltip();
        form.Resize+=(s,e)=>{if(form.WindowState==FormWindowState.Minimized&&!quitting)HideToTray();else if(form.WindowState!=FormWindowState.Minimized&&form.Visible)restoreState=form.WindowState;};
        form.FormClosing+=(s,e)=>{if(!quitting&&(e.CloseReason==CloseReason.UserClosing||e.CloseReason==CloseReason.None||e.CloseReason==CloseReason.TaskManagerClosing)){e.Cancel=true;HideToTray();}};
        activation.Tick+=(s,e)=>{if(instance?.ShowRequested()==true)Restore();};
        if(instance!=null)activation.Start();
        UpdateTooltip();
    }
    public event EventHandler? VoiceRequested;
    public bool Hidden=>!form.Visible&&!form.ShowInTaskbar;
    public void HideToTray(){if(quitting)return;form.Hide();form.ShowInTaskbar=false;}
    public void Restore(){
        if(quitting)return;if(!form.Visible){form.ShowInTaskbar=true;form.WindowState=restoreState;form.Show();}form.Activate();
    }
    public void Quit(){if(quitting)return;quitting=true;voice.Stop();icon.Visible=false;form.Close();}
    private void UpdateTooltip(){voiceStatus.Text=voice.Armed?"Voice shortcuts enabled":"Voice shortcuts disabled";var text="AI Control Center\n"+voice.ShortcutStatus;icon.Text=text.Length>63?text[..63]:text;}
    public void Dispose(){if(disposed)return;disposed=true;activation.Stop();activation.Dispose();icon.Visible=false;icon.Dispose();menu.Dispose();}
}
