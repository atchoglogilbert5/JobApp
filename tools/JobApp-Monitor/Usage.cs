using System;
using System.IO;
using System.Drawing;
using System.Windows.Forms;
using System.Diagnostics;
using System.Web.Script.Serialization;
using System.Threading.Tasks;
using System.Collections.Generic;
partial class Board {
 public class Window {public int usedPercent; public int? windowDurationMins; public long? resetsAt;}
 public class Limits {public Window primary,secondary;}
 public class Result {public Limits rateLimits;}
 public class Reply {public int? id;public Result result;}
 static Limits ReadLimits(){
 var info=new ProcessStartInfo("codex.exe","app-server"){CreateNoWindow=true,UseShellExecute=false,RedirectStandardInput=true,RedirectStandardOutput=true,RedirectStandardError=true};
 info.EnvironmentVariables.Remove("OPENAI_API_KEY"); info.EnvironmentVariables.Remove("CODEX_API_KEY");
 using(var p=Process.Start(info)){
 p.BeginErrorReadLine();
 try{
 var serializer=new JavaScriptSerializer();
 var until=DateTime.UtcNow.AddSeconds(22);
 p.StandardInput.WriteLine("{\"method\":\"initialize\",\"id\":1,\"params\":{\"clientInfo\":{\"name\":\"jobapp_monitor\",\"version\":\"1.0\"}}}");
 while(true){
 var line=p.StandardOutput.ReadLineAsync();
 var timeout=(int)(until-DateTime.UtcNow).TotalMilliseconds;
 if(timeout<=0||!line.Wait(timeout)||line.Result==null)throw new IOException();
 var reply=serializer.Deserialize<Reply>(line.Result);
 if(reply.id==1){
 p.StandardInput.WriteLine("{\"method\":\"initialized\"}");
 p.StandardInput.WriteLine("{\"method\":\"account/rateLimits/read\",\"id\":2}");
 }
 if(reply.id==2)return reply.result.rateLimits;
 }
 }finally{p.StandardInput.Close();if(!p.WaitForExit(1500))p.Kill();}
 }}
 Label quota=new Label(),trend=new Label(),speed=new Label();
 Button slower=new Button(),faster=new Button(),checkUsage=new Button();
 int[] waits={30,15,5,1,0}; int pace=4;
 DateTime nextUsage=DateTime.MinValue;
 bool reading;
 string Display(Window w){
 if(w==null)return "Unavailable";
 return (w.windowDurationMins==10080?"Weekly":w.windowDurationMins==null?"Current":w.windowDurationMins%60==0?w.windowDurationMins/60+"h":w.windowDurationMins+"m")+"   "+w.usedPercent+"% used"+(w.resetsAt.HasValue?"   ·   resets "+DateTimeOffset.FromUnixTimeSeconds(w.resetsAt.Value).LocalDateTime.ToString("ddd HH:mm"):"");
 }
 static string Compare(int now,int last,int earlier){
 int a=now-last,b=last-earlier;
 return (a<b?"Slowing down":a>b?"Speeding up":"Steady")+"   ·   "+a+" vs "+b+" points";
 }
 string Measure(Window w){
 if(w==null||w.resetsAt==null)return "Trend unavailable";
 var path=gitPath("l3-usage-history");
 long now=DateTimeOffset.UtcNow.ToUnixTimeSeconds();
 var rows=new List<string>();int hour=-1,two=-1,previous=-1;long recent=0;
 if(File.Exists(path))foreach(var line in File.ReadAllLines(path)){
 var parts=line.Split(',');long t,reset;int n;
 if(parts.Length!=3||!long.TryParse(parts[0],out t)||!long.TryParse(parts[1],out reset)||!int.TryParse(parts[2],out n)||Math.Abs(reset-w.resetsAt.Value)>60||now-t>7500||t>now)continue;
 if(n<previous){rows.Clear();hour=two=-1;}
 previous=n;recent=t;rows.Add(line);
 if(Math.Abs(now-t-3600)<=150)hour=n;
 if(Math.Abs(now-t-7200)<=150)two=n;
 }
 if(w.usedPercent<previous){rows.Clear();hour=two=-1;recent=0;}
 if(now-recent>=30)rows.Add(now+","+w.resetsAt+","+w.usedPercent);
 File.WriteAllLines(path,rows);
 return hour<0?"Collecting the first hour of data":two<0?"Last hour: "+(w.usedPercent-hour)+" points · collecting comparison":Compare(w.usedPercent,hour,two);
 }
 async void UpdateUsage(){
 if(reading||DateTime.Now<nextUsage)return;
 reading=true;checkUsage.Enabled=false;
 try{
 var data=await Task.Run(()=>ReadLimits());
 meter.Text=(data.primary==null?"Short window —":Display(data.primary).Split('·')[0].Trim())+"\n"+(data.secondary==null?"Weekly —":Display(data.secondary).Split('·')[0].Trim());quota.Text=Display(data.primary)+"\n"+Display(data.secondary);
 trend.Text=Measure(data.primary)+"\nLast hour vs prior hour   ·   "+DateTime.Now.ToString("HH:mm");
 }catch{meter.Text="Usage unavailable";quota.Text="Codex usage unavailable";trend.Text="No fresh reading. Retrying automatically.";}
 finally{reading=false;checkUsage.Enabled=true;nextUsage=DateTime.Now.AddMinutes(2);}
 }
 int Delay(){
 var path=gitPath("l3-finished");
 if(!File.Exists(path))return 0;
 return Math.Max(0,(int)Math.Ceiling((File.GetLastWriteTimeUtc(path).AddMinutes(waits[pace])-DateTime.UtcNow).TotalSeconds));
 }
 void Pace(int change){
 pace=Math.Max(0,Math.Min(4,pace+change));
 if(change!=0)File.WriteAllText(gitPath("l3-pace"),waits[pace].ToString());
 speed.Text=pace==4?"Max speed · no gap":waits[pace]+" min between features";
 slower.Enabled=pace>0;faster.Enabled=pace<4;
 }
 void UsageUI(TableLayoutPanel panel){
 int minutes;
 if(File.Exists(gitPath("l3-pace"))&&int.TryParse(File.ReadAllText(gitPath("l3-pace")),out minutes)&&Array.IndexOf(waits,minutes)>=0)pace=Array.IndexOf(waits,minutes);
 var group=new TableLayoutPanel(){Dock=DockStyle.Fill,ColumnCount=2,RowCount=2,Margin=Padding.Empty};
 panel.Controls.Add(group,2,3);
 group.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));group.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));
 group.RowStyles.Add(new RowStyle(SizeType.Absolute,32));group.RowStyles.Add(new RowStyle(SizeType.Percent,100));
 group.Controls.Add(speed,0,0);group.SetColumnSpan(speed,2);group.Controls.Add(slower,0,1);group.Controls.Add(faster,1,1);
 panel.Controls.Add(quota,0,3);panel.Controls.Add(trend,1,3);
 foreach(var l in new Label[]{quota,trend,speed}){l.Dock=DockStyle.Fill;l.TextAlign=ContentAlignment.MiddleCenter;l.Font=new Font(Font.FontFamily,10,FontStyle.Bold);}
 quota.Text="Reading Codex usage…";trend.Text="Checking usage trend…";
 foreach(var b in new Button[]{slower,faster})b.Dock=DockStyle.Fill;
 slower.Text="−  Slow down";faster.Text="+  Speed up";
 slower.Click+=(s,e)=>Pace(-1);faster.Click+=(s,e)=>Pace(1);Pace(0);
 }
}
