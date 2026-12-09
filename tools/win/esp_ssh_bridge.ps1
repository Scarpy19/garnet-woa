param([string]$Target = '127.0.0.1:22')
$ErrorActionPreference = 'Stop'
$Root = 'C:\drivers\espbridge'
$Log = Join-Path $Root 'bridge.log'
New-Item -ItemType Directory -Path $Root -Force | Out-Null

Add-Type -Language CSharp -ReferencedAssemblies System.dll,System.Core.dll,System.Management.dll -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Ports;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Management;

public static class EspBridge {
 static readonly object logLock=new object();
 static string logPath;
 static void Log(string s) { lock(logLock) { try { var f=new FileInfo(logPath); if(f.Exists && f.Length>1048576) { string old=logPath+".old"; if(File.Exists(old)) File.Delete(old); File.Move(logPath,old); } File.AppendAllText(logPath,DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")+" "+s+Environment.NewLine); } catch {} } }
 static string FindPort() {
  try { using(var q=new ManagementObjectSearcher("SELECT Name,PNPDeviceID FROM Win32_PnPEntity WHERE PNPDeviceID LIKE '%VID_303A&PID_1001%'")) foreach(ManagementObject d in q.Get()) { string n=(string)d["Name"]; var m=System.Text.RegularExpressions.Regex.Match(n??"",@"\((COM\d+)\)"); if(m.Success)return m.Groups[1].Value; } } catch {}
  try { using(var k=Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"HARDWARE\DEVICEMAP\SERIALCOMM")) foreach(string n in k.GetValueNames()) { string v=Convert.ToString(k.GetValue(n)); if(n.IndexOf("VID_303A&PID_1001",StringComparison.OrdinalIgnoreCase)>=0)return v; } } catch {}
  return null;
 }
 static byte[] Frame(byte t,byte ch,byte[] d) { byte[] b=new byte[5+d.Length]; b[0]=0xA5;b[1]=t;b[2]=ch;b[3]=(byte)d.Length;b[4]=(byte)(d.Length>>8);Buffer.BlockCopy(d,0,b,5,d.Length);return b; }
 sealed class Run {
  readonly SerialPort p; readonly string host; readonly int port; readonly object wl=new object(), sl=new object(), cl=new object();
  readonly Dictionary<byte,TcpClient> socks=new Dictionary<byte,TcpClient>(); readonly AutoResetEvent credit=new AutoResetEvent(false); readonly ManualResetEvent ready=new ManualResetEvent(false); int inflight; volatile bool stop;
   const int Window=3072, Chunk=Window/2-5;
  public Run(SerialPort x,string h,int n){p=x;host=h;port=n;}
  void Send(byte t,byte ch,byte[] data) {
   if(stop)return; ready.WaitOne();
    for(int i=0;i<Math.Max(1,data.Length);i+=Chunk) { int n=Math.Min(Chunk,data.Length-i); byte[] d=new byte[n];if(n>0)Buffer.BlockCopy(data,i,d,0,n);byte[] f=Frame(t,ch,d);
     if(t=='D') Monitor.Enter(cl);
     try { while(true) { lock(wl) { if(stop)return; if(inflight+f.Length<=Window) { inflight+=f.Length; p.Write(f,0,f.Length); break; } } credit.WaitOne(100); } } finally {if(t=='D')Monitor.Exit(cl);}
    }
   }
   void Pump(byte ch,TcpClient c) { try { byte[] b=new byte[1024];int n;while(!stop&&(n=c.GetStream().Read(b,0,b.Length))>0){byte[] d=new byte[n];Buffer.BlockCopy(b,0,d,0,n);Send((byte)'D',ch,d);} }catch{} finally {bool current=false;lock(sl){if(socks.ContainsKey(ch)&&socks[ch]==c){socks.Remove(ch);current=true;}}if(current)try{Send((byte)'C',ch,new byte[0]);}catch{}try{c.Close();}catch{} } }
  public void Execute() {
   var reader=new Thread(()=>{try{ReadLoop();}catch(Exception e){Log("serial: "+e.Message);stop=true;credit.Set();ready.Set();CloseAll();}});reader.IsBackground=true;reader.Start();
   while(!stop){try{Send((byte)'P',0,new byte[0]);}catch(Exception e){Log("serial: "+e.Message);stop=true;} Thread.Sleep(1000);}
   CloseAll(); reader.Join(1500); if(stop) throw new IOException("serial bridge stopped");
  }
  void CloseAll(){lock(sl){foreach(var c in socks.Values)try{c.Close();}catch{} socks.Clear();}}
  void ReadLoop() {
   var buf=new List<byte>(); byte[] tmp=new byte[4096];
   while(!stop){int n;try{n=p.Read(tmp,0,tmp.Length);}catch(TimeoutException){continue;}for(int i=0;i<n;i++)buf.Add(tmp[i]);
    while(buf.Count>=5){int a=buf.IndexOf(0xA5);if(a<0){buf.Clear();break;}if(a>0)buf.RemoveRange(0,a);int len=buf[3]|buf[4]<<8;byte t=buf[1],ch=buf[2];if(len>1024||"OCDRA".IndexOf((char)t)<0){buf.RemoveAt(0);continue;}if(buf.Count<5+len)break;byte[] d=buf.GetRange(5,len).ToArray();buf.RemoveRange(0,5+len);Handle(t,ch,d);}
   }
  }
  void Handle(byte t,byte ch,byte[] d) {
    if(t=='A'&&ch==254&&d.Length==2){lock(wl){inflight=Math.Max(0,inflight-(d[0]|d[1]<<8));}credit.Set();return;}
   if(t=='R'&&ch==255){string s=Encoding.UTF8.GetString(d);if(s.Contains("st3")){Log("ESP "+s);ready.Set();}return;}
   if(t=='O'){try{var c=new TcpClient();c.NoDelay=true;c.Connect(host,port);lock(sl){if(socks.ContainsKey(ch))socks[ch].Close();socks[ch]=c;}var th=new Thread(()=>Pump(ch,c));th.IsBackground=true;th.Start();Log("open ch"+ch);}catch{Send((byte)'C',ch,new byte[0]);}return;}
   if(t=='D'){lock(sl){TcpClient c;if(socks.TryGetValue(ch,out c))c.GetStream().Write(d,0,d.Length);}return;}
   if(t=='C'){lock(sl){TcpClient c;if(socks.TryGetValue(ch,out c)){socks.Remove(ch);c.Close();Log("close ch"+ch);}}}
  }
 }
 public static void Start(string target,string path) {
  logPath=path; string[] hp=target.Split(':'); if(hp.Length!=2)throw new ArgumentException("Target must be host:port"); int port=int.Parse(hp[1]);
   while(true){SerialPort p=null;try{string name=null;while(name==null){name=FindPort();if(name==null){Log("waiting for ESP COM port");Thread.Sleep(2000);}} Log("opening "+name);p=new SerialPort(name,115200);p.DtrEnable=true;p.RtsEnable=true;p.WriteTimeout=2000;p.ReadTimeout=200; p.Open();new Run(p,hp[0],port).Execute();}
   catch(Exception e){Log("bridge restart: "+e.Message);}finally{if(p!=null)try{p.Close();p.Dispose();}catch{}}
   Thread.Sleep(2000);
  }
 }
}
'@
[EspBridge]::Start($Target, $Log)
