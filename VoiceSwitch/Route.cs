using System;
using System.Collections.Generic;
namespace VoiceSwitch;
internal record Pair(bool ChatMuted,bool DiscordMuted) {
    public static Pair Chat = new(false,true), Discord = new(true,false);
    public bool Exclusive => ChatMuted != DiscordMuted;
    public Pair Opposite() => new(!ChatMuted,!DiscordMuted);
    public string Label => this == Chat ? "ChatGPT only" : this == Discord ? "Discord only" : ChatMuted ? "Both muted" : "Both unmuted";
}
internal record Snapshot(string ChatId,string DiscordId,Pair State) {
    public bool SameTargets(Snapshot other) => ChatId == other.ChatId && DiscordId == other.DiscordId;
}
internal interface IControls {
    Snapshot Read();
    void Set(bool chat,bool muted,Snapshot expected);
}
internal class Router(IControls controls) {
    private Pair preferred = Pair.Chat;
    private Snapshot? before, applied;
    public bool Holding => before != null;
    public Snapshot Read() => controls.Read();
    public Pair Swap(){
        if(Holding) throw new InvalidOperationException("Release hold-to-talk first.");
        var current=Read();
        var desired=current.State.Exclusive ? current.State.Opposite() : preferred;
        var result=Apply(current,desired); preferred=result.State; return result.State;
    }
    public Pair Hold(){
        if(Holding) throw new InvalidOperationException("Already holding.");
        var current=Read();
        var desired=current.State.Exclusive ? current.State.Opposite() : preferred.Opposite();
        var result=Apply(current,desired);
        before=current; applied=result; return result.State;
    }
    public string Release(){
        if(before==null || applied==null) return "No temporary route.";
        var prior=before; var expected=applied; before=null; applied=null;
        var current=Read();
        if(!current.SameTargets(expected) || current.State!=expected.State) return "Manual change or call changed; not restoring.";
        return "Restored: "+Apply(current,prior.State).State.Label;
    }
    private Snapshot Apply(Snapshot initial,Pair desired){
        var current=initial;
        // Mute unwanted destinations first. Never unmute a destination unless all earlier changes verified.
        foreach(var change in new[]{(chat:true,muted:true),(chat:false,muted:true),(chat:true,muted:false),(chat:false,muted:false)}){
            bool target=change.chat?desired.ChatMuted:desired.DiscordMuted;
            bool original=change.chat?current.State.ChatMuted:current.State.DiscordMuted;
            if(target!=change.muted || original==target) continue;
            var fresh=Read();
            if(!current.SameTargets(fresh)||fresh.State!=current.State) throw new InvalidOperationException("Call state changed; stopped. Check both mute controls.");
            controls.Set(change.chat,target,fresh);
            var next=Read();
            var expected=change.chat?new Pair(target,current.State.DiscordMuted):new Pair(current.State.ChatMuted,target);
            if(!current.SameTargets(next)||next.State!=expected) throw new InvalidOperationException("Mute change could not be verified; stopped. Check both controls.");
            current=next;
        }
        return current;
    }
}
internal class FakeControls(Pair state):IControls {
    public Snapshot Current=new("chat","discord",state);
    public List<string> Changes=[];
    public bool Fail;
    public Snapshot Read()=>Current;
    public void Set(bool chat,bool muted,Snapshot expected){
        if(Fail) throw new InvalidOperationException("test failure");
        Changes.Add((chat?"chat":"discord")+":"+muted);
        Current=Current with {State=chat?Current.State with {ChatMuted=muted}:Current.State with {DiscordMuted=muted}};
    }
}
internal static class RouteTests{
    public static void Run(){
        static void Check(bool ok,string name){if(!ok)throw new Exception(name);}
        var a=new FakeControls(Pair.Chat); var r=new Router(a);
        Check(r.Swap()==Pair.Discord && string.Join(",",a.Changes)=="chat:True,discord:False","break before make");
        Check(r.Swap()==Pair.Chat,"second swap"); Check(r.Hold()==Pair.Discord,"hold"); Check(r.Release()=="Restored: ChatGPT only","release");
        a=new FakeControls(new(false,false));r=new Router(a);
        Check(r.Hold()==Pair.Discord,"both unmuted hold"); Check(r.Release()=="Restored: Both unmuted","both unmuted restore");
        a=new FakeControls(new(true,true));r=new Router(a);
        Check(r.Hold()==Pair.Discord,"both muted hold"); Check(r.Release()=="Restored: Both muted","both muted restore");
        a=new FakeControls(Pair.Chat);r=new Router(a);r.Hold();a.Current=a.Current with {State=new Pair(false,false)};
        Check(r.Release().StartsWith("Manual")&&a.Current.State==new Pair(false,false),"manual override");
        a=new FakeControls(Pair.Chat);r=new Router(a);r.Hold();a.Current=a.Current with {ChatId="new"};
        Check(r.Release().StartsWith("Manual"),"new session");
        a=new FakeControls(Pair.Chat){Fail=true};r=new Router(a);bool caught=false;
        try{r.Swap();}catch(InvalidOperationException){caught=true;}
        Check(caught&&a.Current.State==Pair.Chat&&a.Changes.Count==0,"failed mute never unmutes");
        Console.WriteLine("11 routing checks passed.");
    }
}