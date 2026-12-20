using System;
using System.IO;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;
using Forms=System.Windows.Forms;

class NetworkWindow:Window {
    const string Url="http://127.0.0.1:18767/";
    readonly Forms.NotifyIcon tray=new Forms.NotifyIcon();
    readonly string folder=AppDomain.CurrentDomain.BaseDirectory;
    readonly string store=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"HomeNetWatch");
    Process worker;
    WebView2 view;
    bool quitting,opening;
    public NetworkWindow() {
        Title="家庭网络"; Width=1210; Height=880; MinWidth=680; MinHeight=520;
        WindowStartupLocation=WindowStartupLocation.CenterScreen;
        Directory.CreateDirectory(store);
        tray.Icon=System.Drawing.SystemIcons.Application;
        using(var bmp=new System.Drawing.Bitmap(32,32))
        using(var g=System.Drawing.Graphics.FromImage(bmp))
        using(var pen=new System.Drawing.Pen(System.Drawing.Color.White,3)){
            g.Clear(System.Drawing.Color.Transparent);
            g.FillEllipse(System.Drawing.Brushes.Teal,0,0,32,32);
            g.DrawArc(pen,3,7,26,26,222,96);
            g.DrawArc(pen,8,13,16,16,222,96);
            g.FillEllipse(System.Drawing.Brushes.White,14,20,4,4);
            tray.Icon=System.Drawing.Icon.FromHandle(bmp.GetHicon());
        }
        tray.Text="家庭网络 · 双击打开";
        var menu=new Forms.ContextMenuStrip();
        menu.Items.Add("打开家庭网络",null,(s,e)=>Open());
        menu.Items.Add("Clash Verge",null,(s,e)=>Quick("clash"));
        menu.Items.Add("路由器管理",null,(s,e)=>Quick("router"));
        menu.Items.Add("可可云",null,(s,e)=>Quick("keke"));
        menu.Items.Add("可可云官网",null,(s,e)=>Quick("keke_web"));
        menu.Items.Add("Hitun 官网",null,(s,e)=>Quick("hitun_web"));
        menu.Items.Add("退出监测",null,(s,e)=>{quitting=true;Close();});
        tray.ContextMenuStrip=menu;
        tray.DoubleClick+=(s,e)=>Open();
        tray.Visible=true;
        Closing+=(s,e)=>{if(!quitting){e.Cancel=true;Hide();Release();}};
        Closed+=(s,e)=>{tray.Dispose();Release();if(worker!=null&&!worker.HasExited)worker.Kill();};
        StartWorker();
        var timer=new DispatcherTimer{Interval=TimeSpan.FromSeconds(8)};
        timer.Tick+=(s,e)=>{if(!quitting && worker!=null && worker.HasExited){StartWorker();if(IsVisible){Release();Open();}}};
        timer.Start();
    }
    void StartWorker(){
        var src=File.ReadAllText(Path.Combine(folder,"source.txt")).Trim();
        var python=File.ReadAllText(Path.Combine(folder,"python.txt")).Trim();
        worker=Process.Start(new ProcessStartInfo(python,"monitor.py "+Process.GetCurrentProcess().Id){
            WorkingDirectory=src,UseShellExecute=false,CreateNoWindow=true});
    }
    void Release(){
        if(view!=null){Content=null;view.Dispose();view=null;}
    }
    void Quick(string key){
        string target;
        switch(key){
            case "clash":target=@"F:\clash verge\clash-verge.exe";break;
            case "router":target="http://192.168.31.1/";break;
            case "keke":target=@"D:\Program Files\可可云\KeKeYun.exe";break;
            case "keke_web":target="https://ke123.top/";break;
            case "hitun_web":target="https://hitun.io/user/";break;
            default:return;
        }
        try{
            var info=new ProcessStartInfo(target){UseShellExecute=true};
            if(!target.StartsWith("http",StringComparison.OrdinalIgnoreCase))info.WorkingDirectory=Path.GetDirectoryName(target);
            Process.Start(info);
        }catch(Exception ex){MessageBox.Show(ex.Message,Title);}
    }
    public async void Open(){
        Show();WindowState=WindowState.Normal;Activate();
        if(opening||view!=null)return;
        opening=true;
        try{
            var env=await CoreWebView2Environment.CreateAsync(null,Path.Combine(store,"WebView"));
            if(!IsVisible)return;
            var browser=new WebView2();
            view=browser;Content=browser;
            await browser.EnsureCoreWebView2Async(env);
            if(view!=browser)return;
            var core=browser.CoreWebView2;
            core.NavigationStarting+=(s,e)=>e.Cancel=e.Uri!=Url;
            core.NewWindowRequested+=(s,e)=>e.Handled=true;
            core.WebMessageReceived+=(s,e)=>{if(e.Source==Url)Quick(e.TryGetWebMessageAsString());};
            for(int i=0;i<50;i++){
                if(view!=browser)return;
                using(var tcp=new System.Net.Sockets.TcpClient()){
                    try{await tcp.ConnectAsync("127.0.0.1",18767);break;}catch(System.Net.Sockets.SocketException){}
                }
                await Task.Delay(150);
            }
            if(view==browser)core.Navigate(Url);
        }catch(Exception ex){Release();if(IsVisible)MessageBox.Show(ex.Message,Title);}
        finally{opening=false;}
    }
    [STAThread] static void Main(string[] args){
        bool first;
        using(var signal=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\HomeNetWatch.Open",out first)){
            if(!first){if(args.Length==0)signal.Set();return;}
            var app=new Application();
            var win=new NetworkWindow();
            var timer=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(500)};
            timer.Tick+=(s,e)=>{if(signal.WaitOne(0))win.Open();};
            timer.Start();
            if(args.Length==0)win.Open();
            app.Run();
        }
    }
}
