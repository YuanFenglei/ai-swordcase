using System;
using System.IO;
using System.Diagnostics;
using System.Threading.Tasks;
using System.Text;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;

class SessionWindow : Window {
    readonly WebView2 view = new WebView2();
    readonly JavaScriptSerializer json = new JavaScriptSerializer();
    readonly DispatcherTimer timer = new DispatcherTimer {Interval=TimeSpan.FromSeconds(2)};
    readonly string root, store;
    string last="";
    class Watch {public string path, state="未知"; public long offset; public DateTime check, latest;}
    readonly Dictionary<string,Watch> watches=new Dictionary<string,Watch>();
    static readonly Regex marker=new Regex("^\\{\"timestamp\":\"[^\"]+\",(?:\"ordinal\":[0-9]+,)?\"type\":\"event_msg\",\"payload\":\\{\"type\":\"(task_started|task_complete|turn_aborted)\"");
    string Activity(string id) {
        Watch w;
        if(!watches.TryGetValue(id,out w)) watches[id]=w=new Watch();
        try {
            if(!File.Exists(w.path)){
                if(DateTime.Now<w.check)return "未知";
                w.check=DateTime.Now.AddSeconds(30);
                var home=Environment.GetEnvironmentVariable("CODEX_HOME")??Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".codex");
                w.path=Directory.EnumerateFiles(Path.Combine(home,"sessions"),"rollout-*-"+id+".jsonl",SearchOption.AllDirectories).FirstOrDefault();
                w.offset=0; w.state="未知";
                if(w.path==null)return "未知";
            }
            using(var f=new FileStream(w.path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
                if(f.Length<w.offset){w.offset=0;w.state="未知";}
                if(f.Length!=w.offset){
                    f.Position=w.offset;
                    byte[] buf=new byte[65536], header=new byte[200];
                    int n,size=0;
                    while((n=f.Read(buf,0,buf.Length))>0){
                        for(int i=0;i<n;i++){
                            if(buf[i]==10){
                                var line=Encoding.ASCII.GetString(header,0,size);
                                if(line.StartsWith("{\"timestamp\":\"")){
                                    var end=line.IndexOf('"',14);
                                    DateTimeOffset ts;
                                    if(end>14 && DateTimeOffset.TryParse(line.Substring(14,end-14),out ts))w.latest=ts.UtcDateTime;
                                }
                                var m=marker.Match(line);
                                if(m.Success)w.state=m.Groups[1].Value=="task_started"?"运行中":m.Groups[1].Value=="task_complete"?"已结束":"已中断";
                                size=0; w.offset=f.Position-n+i+1;
                            }else if(size<header.Length)header[size++]=buf[i];
                        }
                    }
                }
            }
            if(w.state=="运行中" && DateTime.UtcNow-w.latest>TimeSpan.FromMinutes(10))return "待核实";
            return w.state;
        }catch{return "未知";}
    }
    string srcPath, dbStamp="";
    bool scanning;
    string Local(string method,string input){
        var info=new ProcessStartInfo("python.exe","-X utf8 -B \""+Path.Combine(srcPath,"local.py")+"\" "+method){
            CreateNoWindow=true,UseShellExecute=false,RedirectStandardInput=true,RedirectStandardOutput=true,StandardOutputEncoding=Encoding.UTF8,WorkingDirectory=srcPath};
        using(var p=Process.Start(info)){
            if(input!=null){var b=Encoding.UTF8.GetBytes(input);p.StandardInput.BaseStream.Write(b,0,b.Length);}
            p.StandardInput.Close();
            var task=p.StandardOutput.ReadToEndAsync();
            if(!p.WaitForExit(15000)){p.Kill();throw new TimeoutException();}
            if(p.ExitCode!=0||task.Result.Length==0)throw new Exception("本地读取失败");
            return task.Result;
        }
    }
    async void Scan(string ids){
        if(scanning)return;
        var db=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),@".gemini\antigravity\conversation_summaries.db");
        var stamp=ids+File.GetLastWriteTimeUtc(db).Ticks+":"+File.GetLastWriteTimeUtc(db+"-wal").Ticks+":"+DateTime.UtcNow.Ticks/TimeSpan.TicksPerMinute;
        if(dbStamp==stamp)return;
        scanning=true;
        try{
            string result=await Task.Run(()=>Local("sessions",ids));
            if(IsLoaded){view.CoreWebView2.PostWebMessageAsJson("{\"catalog\":"+result+"}");if(!result.Contains("\"notice\":"))dbStamp=stamp;}
        }catch{if(IsLoaded)view.CoreWebView2.PostWebMessageAsString("Antigravity 会话读取失败");}
        finally{scanning=false;}
    }
    void Refresh(){
        var ag=new List<string>();
        var rows=new List<object>();int errors=0;
        foreach(var dir in Directory.GetDirectories(store)){
            var path=Path.Combine(dir,"events.json");
            if(!File.Exists(path))continue;
            try{
                var id=Path.GetFileName(dir);
                Guid g;
                if(!Guid.TryParseExact(id,"D",out g))continue;
                var row=json.Deserialize<Dictionary<string,object>>(File.ReadAllText(path));
                if((string)row["id"]!=id || !row.ContainsKey("nodes") || !row.ContainsKey("decisions"))throw new InvalidDataException();
                bool external=row.ContainsKey("source") && (string)row["source"]=="Antigravity";
                if(external)ag.Add(id);
                row["activity"]=external?"未知":Activity(id); rows.Add(row);
            }catch{errors++;}
        }
        if(ag.Count>0)Scan(json.Serialize(ag));else dbStamp="";
        string payload=json.Serialize(new{rows,errors});
        if(payload!=last){view.CoreWebView2.PostWebMessageAsJson(payload);last=payload;}
    }
    SessionWindow(string src){
        srcPath=src;
        root=Path.GetFullPath(Path.Combine(src,@"..\..\.."));
        store=Path.Combine(root,@"_local\ai-sessions");Directory.CreateDirectory(store);
        Title="AI 工作台 · 会话版";Width=Math.Min(1440,SystemParameters.WorkArea.Width);Height=Math.Min(900,SystemParameters.WorkArea.Height);MinWidth=960;MinHeight=530;
        WindowStartupLocation=WindowStartupLocation.CenterScreen;Content=view;
        Loaded+=async delegate{
            try{
                var env=await CoreWebView2Environment.CreateAsync(null,Path.Combine(root,@"_local\ai-view"));
                await view.EnsureCoreWebView2Async(env);
                var web=view.CoreWebView2;
                string home=new Uri(Path.Combine(src,"index.html")).AbsoluteUri;
                web.NavigationStarting+=(s,e)=>{if(e.Uri!=home)e.Cancel=true;};
                web.WebMessageReceived+=async (s,e)=>{
                    try{
                        string rel=e.TryGetWebMessageAsString();
                        if(rel.StartsWith("export:")){
                            Guid key;
                            if(!Guid.TryParseExact(rel.Substring(7),"D",out key))return;
                            var source=Path.Combine(store,key.ToString(),"events.json");
                            if(!File.Exists(source)){web.PostWebMessageAsString("此会话尚无结构化记录");return;}
                            var save=new Microsoft.Win32.SaveFileDialog{FileName=key+".json",Filter="JSON|*.json"};
                            if(save.ShowDialog(this)==true)File.Copy(source,save.FileName,true);
                            return;
                        }
                        if(rel.StartsWith("preview:")){
                            var result=await Task.Run(()=>Local("preview",rel.Substring(8)));
                            web.PostWebMessageAsJson("{\"preview\":"+result+"}");return;
                        }
                        if(rel.StartsWith("github:")){
                            var url=rel.Substring(7);
                            if(Regex.IsMatch(url,@"^https://github\.com/[\w.-]+/[\w.-]+/(compare|commit|pull)/[a-zA-Z0-9._/-]+\z"))
                                Process.Start(new ProcessStartInfo(url){UseShellExecute=true});
                            return;
                        }
                        if(rel=="ready"){dbStamp="";last="";Refresh();timer.Start();return;}
                        var p=Path.GetFullPath(Path.Combine(root,rel));
                        if(p.StartsWith(root+"\\",StringComparison.OrdinalIgnoreCase)&&File.Exists(p)&&p.IndexOf('"')<0)
                            System.Diagnostics.Process.Start("explorer.exe","/select,\""+p+"\"");
                        else web.PostWebMessageAsString("未找到仓库内的文件");
                    }catch{web.PostWebMessageAsString("无法定位文件");}
                };
                timer.Tick+=delegate{Refresh();};
                web.Navigate(home);
            }catch(Exception ex){MessageBox.Show(ex.Message);Close();}
        };
    }
    [STAThread] static void Main(string[] args){new Application().Run(new SessionWindow(args[0]));}
}


