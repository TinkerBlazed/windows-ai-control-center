using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows.Automation;
namespace VoiceSwitch;
internal sealed class NativeControls:IControls {
    private record Target(string Id, bool Muted, TogglePattern Pattern);
    private static bool IsTrusted(Process p,bool chat){
        if(p.SessionId!=Process.GetCurrentProcess().SessionId) return false;
        var path=p.MainModule?.FileName??"";
        if(chat){
            var root=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"WindowsApps")+Path.DirectorySeparatorChar;
            if(!path.StartsWith(root,StringComparison.OrdinalIgnoreCase))return false;
            var parts=path[root.Length..].Split(Path.DirectorySeparatorChar);
            return parts.Length==3 && parts[0].StartsWith("OpenAI.Codex_",StringComparison.OrdinalIgnoreCase)&&parts[0].EndsWith("_2p2nqsd0c76g0",StringComparison.OrdinalIgnoreCase)&&parts[1]=="app"&&parts[2]=="ChatGPT.exe";
        }
        var discord=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Discord")+Path.DirectorySeparatorChar;
        if(!path.StartsWith(discord,StringComparison.OrdinalIgnoreCase))return false;
        var ds=path[discord.Length..].Split(Path.DirectorySeparatorChar);
        return ds.Length==2 && ds[0].StartsWith("app-",StringComparison.OrdinalIgnoreCase)&&ds[1]=="Discord.exe";
    }
    private static Target Find(bool chat){
        string app=chat?"ChatGPT":"Discord";
        var list=Process.GetProcessesByName(app);
        try{
            var windows=list.Where(p=>{try{return p.MainWindowHandle!=IntPtr.Zero&&IsTrusted(p,chat);}catch{return false;}}).ToArray();
            if(windows.Length!=1)throw new InvalidOperationException(app+": open one verified desktop window.");
            var p=windows[0];
            var root=AutomationElement.FromHandle(p.MainWindowHandle);
            var type=new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button);
            var names=chat?new[]{"Mute microphone","Unmute microphone"}:new[]{"Mute","Unmute","Deafen","Undeafen","Disconnect"};
            var nameFilter=new OrCondition(names.Select(n=>(Condition)new PropertyCondition(AutomationElement.NameProperty,n)).ToArray());
            var buttons=root.FindAll(TreeScope.Descendants,new AndCondition(type,nameFilter)).Cast<AutomationElement>().Where(e=>e.Current.IsEnabled&&!e.Current.IsOffscreen).ToArray();
            if(!chat){
                if(!buttons.Any(e=>e.Current.Name=="Disconnect"))throw new InvalidOperationException("Discord: active voice connection not verified.");
                var deafen=buttons.Where(e=>e.Current.Name is "Deafen" or "Undeafen").ToArray();
                if(deafen.Length!=1 || !deafen[0].TryGetCurrentPattern(TogglePattern.Pattern,out var d)||((TogglePattern)d).Current.ToggleState!=ToggleState.Off||deafen[0].Current.Name!="Deafen")
                    throw new InvalidOperationException("Discord: cannot verify that you're not deafened.");
            }
            var mutedNames=chat?new[]{"Mute microphone","Unmute microphone"}:new[]{"Mute","Unmute"};
            var m=buttons.Where(e=>mutedNames.Contains(e.Current.Name)).ToArray();
            if(m.Length!=1||!m[0].TryGetCurrentPattern(TogglePattern.Pattern,out var raw))throw new InvalidOperationException(app+": microphone control unavailable. Keep the active call window available.");
            var pattern=(TogglePattern)raw; var state=pattern.Current.ToggleState;
            if(state==ToggleState.Indeterminate)throw new InvalidOperationException(app+": microphone state unknown.");
            bool off=state==ToggleState.On;
            // Discord keeps the accessible name "Mute" with both ToggleState values; ChatGPT updates its label.
            if((chat && off!=m[0].Current.Name.StartsWith("Unmute",StringComparison.Ordinal)) || (!chat && !off && m[0].Current.Name=="Unmute"))throw new InvalidOperationException(app+": mute control state ambiguous.");
            string identity=p.Id+":"+p.StartTime.Ticks+":"+p.MainWindowHandle+":"+string.Join(".",m[0].GetRuntimeId());
            return new(identity,off,pattern);
        }finally{foreach(var p in list)p.Dispose();}
    }
    public Snapshot Read(){
        var chat=Find(true); var discord=Find(false); return new(chat.Id,discord.Id,new(chat.Muted,discord.Muted));
    }
    public void Set(bool chat,bool muted,Snapshot expected){
        var t=Find(chat); var prior=chat?expected.State.ChatMuted:expected.State.DiscordMuted;
        if(t.Id!=(chat?expected.ChatId:expected.DiscordId)||t.Muted!=prior)throw new InvalidOperationException("Call control changed before action.");
        if(t.Muted==muted)return;
        t.Pattern.Toggle();
        // Wait briefly for the app's accessible state to settle. No repeated toggle.
        for(int i=0;i<12;i++){
            Thread.Sleep(45);
            try{var after=Find(chat);if(after.Id==t.Id&&after.Muted==muted)return;}catch{}
        }
        throw new InvalidOperationException("The application's mute change was not verified.");
    }
}