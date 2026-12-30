using System;
using System.IO;
using System.Drawing;
using System.Diagnostics;
using System.Windows.Forms;
using System.Web.Script.Serialization;
using System.Threading.Tasks;
using System.Collections.Generic;
partial class Board:Form{
 string root=Directory.Exists(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"JobApp")) ? Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"JobApp") : Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"..",".."));
 Label state=new Label(),build=new Label(),note=new Label();
 ListBox[] lists=new ListBox[4];Label[] heads=new Label[4];
 string[] titles={"Still to do","Implementing","Testing","Finished"};
 Timer timer=new Timer(); bool loading;
 public class BuildInfo{public string status,conclusion,headBranch,displayTitle,headSha;} public class Tracker{public Entry[] features;}
 public class Entry{public string id,name,group,implementation,test_status,notes; public bool provisional; public string[] tests;public Evidence test_evidence; public override string ToString(){return name+(implementation=="partial"?" (partial)":"")+(provisional?" (provisional)":implementation=="paused"?" (paused)":test_status=="failed"?" (failed)":"");}}
 public class Evidence{public bool stream_complete;public string run_id;}
 string Run(string exe,string args){
 var info=new ProcessStartInfo(exe,args){WorkingDirectory=root,UseShellExecute=false,CreateNoWindow=true,RedirectStandardError=true,RedirectStandardOutput=true,StandardOutputEncoding=System.Text.Encoding.UTF8};
 using(var p=Process.Start(info)){var stdout=p.StandardOutput.ReadToEndAsync();var stderr=p.StandardError.ReadToEndAsync();if(!p.WaitForExit(12000)){p.Kill();throw new Exception();}var output=stdout.Result+(exe=="codex.exe"?stderr.Result:"");if(p.ExitCode!=0)throw new Exception();return output.Trim();}}
 int zone=0;
 string[] zones={"Dev","Shifts","Companies","Workers"};
 Button[] tabs=new Button[4];
 int[] counts=new int[4],finished=new int[4];
 bool InZone(Entry f,int z){
 if(z==0)return true;
 if(z==1)return f.id.Contains("shift")||f.id.Contains("applicant")||f.id=="firebase_applications"||f.id=="clock_in"||f.id=="clock_out"||f.id=="verify_hours";
 if(z==2)return f.group=="Employer"||f.id=="firebase_companies"||f.id=="contracts";
 return f.group=="Employee"||f.id=="firebase_employees"||f.id=="firebase_applications";
 }
 void TabColors(){
 for(int i=0;i<4;i++){
 var t=tabs[i];ButtonStyle(t);
 t.BackColor=i==zone?(dark?Color.FromArgb(25,65,68):Color.FromArgb(209,242,235)):surface;
 t.ForeColor=i==zone?accent:muted;
 t.Text=zones[i];
 }}
 void DrawBoard(){
 var data=new JavaScriptSerializer().Deserialize<Tracker>(File.ReadAllText(Path.Combine(root,"features.json")));
 Array.Clear(counts,0,4);Array.Clear(finished,0,4);
 foreach(var list in lists)list.Items.Clear();
 bool here=false;
 foreach(var f in data.features){
 int n=Stage(f);
 for(int z=0;z<4;z++)if(InZone(f,z)){counts[z]++;if(n==3)finished[z]++;}
 if(!InZone(f,zone))continue;
 if(f.id==workId)here=true;
 lists[n].Items.Add(f);}
 OrderRows();TabColors();
 for(int i=0;i<4;i++)heads[i].Text="  "+lists[i].Items.Count.ToString("00")+"     "+titles[i];
 progressText.Text=finished[zone]+" of "+counts[zone]+" finished";
 fill.Width=rail.Width*finished[zone]/Math.Max(1,counts[zone]);
 ShowGroup(chosen==6?6:parallelId!=""&&lists[1].Items.Count>0?1:active&&here&&workStage>0?workStage:chosen);
 }
 Label[] phases=new Label[3];
 string[] phaseNames={"Syncing features","Developing","Upload && GitHub tests"};
 string codex="Checking Codex",task="",latest="Checking GitHub",previous="";
 DateTime next=DateTime.MinValue;
 bool active;
 string gitPath(string path){
 var dir=Path.Combine(root,".git");
 if(File.Exists(dir)) dir=Path.GetFullPath(Path.Combine(root,File.ReadAllText(dir).Substring(7).Trim()));
 return Path.Combine(dir,path);
 }
 void Phase(int index,string detail){
 for(int i=0;i<3;i++){
 var l=phases[i];bool on=i==index;
 l.BackColor=on?Color.FromArgb(68,244,187):dark?Color.FromArgb(34,44,63):Color.FromArgb(220,227,238);
 l.ForeColor=on?Color.FromArgb(4,42,37):dark?Color.FromArgb(161,177,200):Color.FromArgb(66,81,104);
 l.Text=(on?"●  NOW   ":"0"+(i+1)+"   ")+phaseNames[i];
 }
 if(index==2&&parallelId!=""){
 phases[1].BackColor=phases[2].BackColor;phases[1].ForeColor=phases[2].ForeColor;
 phases[1].Text="●  NOW   Developing";
 detail="Developing "+parallelId.Replace('_',' ')+"   ·   "+detail;
 }
 state.Text="JobApp    /    "+detail;
 state.AutoEllipsis=true;
 }
 bool Report(string line,string owner){
 var fields=line.Trim().Split('|');
 if(fields.Length!=3||fields[0]!=owner||owner=="")return false;
 string[] codes={"fetch","develop","localtest","done","push","uploaded","testing","merge","verify","blocked"};
 string[] names={"Syncing features","Developing","Developing  /  Local checks","Preparing GitHub upload","Uploading","Starting GitHub checks","Testing on GitHub","Merging","Checking main build","Blocked"};
 int i=Array.IndexOf(codes,fields[1]);if(i<0)return false;
 workId=fields[2];workStage=new int[]{-1,1,1,1,1,1,2,2,2,-1}[i];
 Phase(i==0?0:i<4?1:i==9?-1:2,names[i]+(workId==""?"":"   /   "+workId.Replace('_',' ')));
 return true;
 }
 void Local(){
 active=File.Exists(gitPath("codex-loop.lock/owner"));
 string branch=File.ReadAllText(gitPath("HEAD")).Trim().Replace("ref: refs/heads/","");
 task=branch.Replace("ai/local-","").Replace('-',' ');
 parallelId="";
 if(active&&File.Exists(gitPath("l3-next"))){
 var nextFields=File.ReadAllText(gitPath("l3-next")).Trim().Split('|');
 if(nextFields.Length==2&&nextFields[0]==File.ReadAllText(gitPath("codex-loop.lock/owner")).Trim())parallelId=nextFields[1];
 }
 workId=""; workStage=-1;
 if(active&&File.Exists(gitPath("l3-stage"))&&Report(File.ReadAllText(gitPath("l3-stage")),File.ReadAllText(gitPath("codex-loop.lock/owner")).Trim()))return;
 if(branch.StartsWith("ai/local-")){
 workId=branch.Substring(9).Replace('-','_');
 string local=gitPath("refs/heads/"+branch);
 string origin=gitPath("refs/remotes/origin/"+branch);
 string sha=File.Exists(local)?File.ReadAllText(local).Trim():"";
 workStage=1;
 if(sha!=""&&File.Exists(origin)&&File.ReadAllText(origin).Trim()==sha){
 workStage=2;
 if(checkedRun!=null&&checkedRun.headBranch==branch&&checkedRun.headSha==sha){
 if(checkedRun.status=="in_progress")workStage=2;
 if(checkedRun.conclusion=="failure")workStage=1;
 }
 }else if(sha!=""&&File.Exists(gitPath("refs/heads/main"))&&File.ReadAllText(gitPath("refs/heads/main")).Trim()!=sha)workStage=1;
 }
 if(!active){
 if(File.Exists(gitPath("l3-paused")))Phase(-1,"Paused");
 else if(Delay()>0)Phase(-1,"Next feature in "+TimeSpan.FromSeconds(Delay()).ToString(@"m\:ss"));else if(syncing)Phase(0,"Syncing features");
 else if(DateTime.Now<retry)Phase(-1,"Sync failed   /   Retrying");
 else Phase(-1,"Ready to sync");
 return;}
 if(File.Exists(gitPath("l3-ready-"+File.ReadAllText(gitPath("codex-loop.lock/owner")).Trim()))){Phase(0,"Synced   /   Waiting for Codex");return;}
 if(branch=="main"){Phase(0,"Syncing features");return;}
 if(!branch.StartsWith("ai/local-")){Phase(-1,"Checking branch  "+branch);return;}
 if(checkedRun!=null && checkedRun.headBranch=="main" && checkedRun.status=="in_progress" && workStage==2 && checkedRun.displayTitle.IndexOf(task,StringComparison.OrdinalIgnoreCase)>=0)workStage=2;
 Phase(workStage==1?1:2,titles[workStage]+"   /   "+task);
 }
 string workId="";
 int workStage=-1;
 string parallelId="";
 BuildInfo checkedRun;
 int Stage(Entry f){
 if(f.provisional||f.implementation=="paused")return 0;
 if(active&&parallelId!=""&&parallelId==f.id)return 1;
 if(active&&workId==f.id&&workStage>0)return workStage;
 if(f.test_status=="failed")return 0;
 if(f.test_evidence!=null&&f.test_evidence.stream_complete&&!String.IsNullOrEmpty(f.test_evidence.run_id)){
 if(f.test_status=="passed"&&f.implementation=="local")return 3;
 if(f.test_status=="partial")return 0;
 }
 if(f.implementation=="partial")return 0;
 return 0;
 }
 bool dark=true;
 Button toggle=new Button();
 string pref=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"monitor-theme.txt");
 void Theme(){
 BackColor=dark?Color.FromArgb(14,20,33):Color.FromArgb(242,246,250);
 ForeColor=dark?Color.WhiteSmoke:Color.FromArgb(25,42,66);
 var bg=dark?Color.FromArgb(29,39,58):Color.White;
 foreach(var l in lists){l.BackColor=bg;l.ForeColor=ForeColor;l.Invalidate();}
 foreach(Control c in Controls[0].Controls)if(c is Button){c.BackColor=bg;c.ForeColor=ForeColor;((Button)c).FlatStyle=FlatStyle.Flat;((Button)c).FlatAppearance.BorderColor=Color.SlateGray;}
 foreach(var btn in new Button[]{toggle,pause,slower,faster}){btn.BackColor=bg;btn.ForeColor=ForeColor;btn.FlatStyle=FlatStyle.Flat;btn.FlatAppearance.BorderColor=Color.SlateGray;}
 PaintBoard();toggle.Text=dark?"Light mode":"Dark mode";
 Local();
 }
 bool syncing,enabled;
 DateTime retry=DateTime.MinValue;
 Button pause=new Button();
 async void StartCycle(){
 if(!enabled||Delay()>0||syncing||DateTime.Now<retry||File.Exists(gitPath("l3-paused"))||Directory.Exists(gitPath("codex-loop.lock")))return;
 syncing=true;Phase(0,"Syncing features");
 try{
 var result=await Task.Run(()=>{
 var info=new ProcessStartInfo(@"C:\Program Files\Git\bin\bash.exe","scripts/codex-loop.sh --start"){WorkingDirectory=root,UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true};
 info.EnvironmentVariables["PYTHON"]=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe").Replace((char)92,'/');
 using(var proc=Process.Start(info)){
 var output=proc.StandardOutput.ReadToEndAsync();var errors=proc.StandardError.ReadToEndAsync();proc.WaitForExit();
 if(proc.ExitCode!=0)throw new Exception(errors.Result);
 return output.Result.Trim().Split((char)10);
 }});
 string line=result[result.Length-1].Trim();
 if(!System.Text.RegularExpressions.Regex.IsMatch(line,@"^OWNER [0-9]+-[0-9]+$"))throw new Exception();
 string key=line.Substring(6);
 if(File.ReadAllText(gitPath("codex-loop.lock/owner")).Trim()!=key)throw new Exception();
 var ready=gitPath("l3-ready-"+key);
 File.WriteAllText(ready+".tmp",line);File.Move(ready+".tmp",ready);
 }catch{retry=DateTime.Now.AddMinutes(1);}
 finally{syncing=false;Local();}
 }
 async void RefreshBoard(){
 try{Local();var current=File.ReadAllText(Path.Combine(root,"features.json"));current+=parallelId+workId+workStage+active;if(current!=previous){DrawBoard();previous=current;}}
 catch{Phase(-1,"Waiting for local tracker");}
 SaveOrder();UpdateUsage();StartCycle();if(loading||DateTime.Now<next)return;UpdateDates();loading=true;
 try{
 codex=await Task.Run(()=>{try{return Run("codex.exe","login status").IndexOf("ChatGPT",StringComparison.OrdinalIgnoreCase)>=0?"Codex signed in":"Check Codex sign-in";}catch{return "Codex status unavailable";}});
 var json=await Task.Run(()=>Run("gh.exe","run list -w flutter.yml -L 1 --json status,conclusion,headBranch,displayTitle,headSha"));
 var run=new JavaScriptSerializer().Deserialize<BuildInfo[]>(json)[0];checkedRun=run;
 latest=(run.status=="completed"?run.conclusion:run.status.Replace('_',' '))+"   ·   "+run.headBranch;
 }catch{latest="GitHub unavailable";}finally{
 build.Text=codex+"     •     Latest build    "+latest+"     •     "+DateTime.Now.ToShortTimeString();
 next=DateTime.Now.AddSeconds(active?20:60);loading=false;}}
 int chosen=0;
 Label heading=new Label(),empty=new Label(),progressText=new Label();
 TableLayoutPanel content,usagePage,nav;
 Button usageButton=new Button();
 Panel fill=new Panel(),rail=new Panel();
 Color accent{get{return dark?Color.FromArgb(86,230,191):Color.FromArgb(0,104,90);}}
 Color surface{get{return dark?Color.FromArgb(24,33,49):Color.White;}}
 Color muted{get{return dark?Color.FromArgb(169,185,207):Color.FromArgb(74,91,112);}}
 Font TypeFace(float size,bool bold=false){return new Font("Segoe UI",size,bold?FontStyle.Bold:FontStyle.Regular);}
 TableLayoutPanel Grid(int cols,params int[] rows){
 var g=new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=cols,RowCount=rows.Length,Margin=Padding.Empty};
 foreach(int h in rows)g.RowStyles.Add(h==0?new RowStyle(SizeType.Percent,100):new RowStyle(SizeType.Absolute,h));
 return g;}
 void TextStyle(Label l,float size,bool bold=false){
 l.Dock=DockStyle.Fill;l.Font=TypeFace(size,bold);l.TextAlign=ContentAlignment.MiddleLeft;l.AutoEllipsis=true;}
 void ButtonStyle(Button b){
 b.Dock=DockStyle.Fill;b.FlatStyle=FlatStyle.Flat;b.FlatAppearance.BorderSize=0;b.Cursor=Cursors.Hand;b.Font=TypeFace(10,true);
 b.BackColor=dark?Color.FromArgb(37,49,69):Color.FromArgb(225,233,243);b.ForeColor=ForeColor;}
 Button refresh=new Button(),jobs=new Button(),prs=new Button();
 void PaintBoard(){
 foreach(var b in new[]{toggle,pause,usageButton,refresh,jobs,prs,slower,faster})ButtonStyle(b);
 content.BackColor=usagePage.BackColor=surface;
 note.ForeColor=empty.ForeColor=build.ForeColor=muted;
 meter.ForeColor=accent;progressText.ForeColor=accent;fill.BackColor=accent;rail.BackColor=dark?Color.FromArgb(50,66,85):Color.FromArgb(212,222,230);
 foreach(var list in lists){list.BackColor=surface;list.ForeColor=ForeColor;}
 OrderRows();TabColors();ShowGroup(chosen);
 }
 void ShowGroup(int selected){
 chosen=selected;
 bool usage=chosen==6;
 content.Visible=!usage;usagePage.Visible=usage;
 usageButton.Text=usage?"←  Features":"Usage && speed";
 for(int i=0;i<4;i++){
 bool current=i==chosen;
 heads[i].BackColor=current?(dark?Color.FromArgb(25,65,68):Color.FromArgb(209,242,235)):BackColor;
 heads[i].ForeColor=current?accent:muted;
 lists[i].Visible=current;
 if(current){
 heading.Text=titles[i]+"   ·   "+lists[i].Items.Count;
 empty.Visible=lists[i].Items.Count==0;
 empty.Text=new[]{"No pending features","No feature in development","No tests running","No verified features yet"}[i];
 note.Text=new[]{"Drag to prioritize. The first eligible feature runs next.","Currently being implemented.","GitHub is running checks.","Dates show the first verified pass on main in local time. Live services may still need setup."}[i];
 if(lists[i].SelectedItem!=null)Details((Entry)lists[i].SelectedItem);
 }}
 }
 void Details(Entry f){
 note.Text=f.name+(chosen==3?"   ·   First verified "+FinishedDate(f):"")+"    ·    "+f.test_status.Replace('_',' ')+"\n"+(!String.IsNullOrEmpty(f.notes)?f.notes:f.tests.Length>0?string.Join(" • ",f.tests):"No tests recorded yet.");
 }
 public Board(){
 Text="JobApp   |   Development monitor";Size=new Size(1110,760);MinimumSize=new Size(880,625);StartPosition=FormStartPosition.CenterScreen;
 Font=TypeFace(11);Padding=new Padding(26,16,26,18);DoubleBuffered=true;
 var frame=Grid(1,58,49,52,36,0,50);Controls.Add(frame);
 var top=Grid(5,0);frame.Controls.Add(top,0,0);
 top.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));foreach(int width in new[]{122,80,100,148})top.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,width));
 TextStyle(state,17,true);var compact=TypeFace(13,true);var wide=state.Font;Resize+=(s,e)=>state.Font=Width<1150?compact:wide;top.Controls.Add(state,0,0);
 int col=1;foreach(var b in new[]{usageButton,pause,toggle}){top.Controls.Add(b,col++,0);b.Margin=new Padding(4,11,4,11);}
 TextStyle(meter,10,true);meter.TextAlign=ContentAlignment.MiddleRight;meter.Text="Usage …";top.Controls.Add(meter,4,0); var track=Grid(3,0);frame.Controls.Add(track,0,2);
 for(int j=0;j<3;j++){track.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,33.33f));phases[j]=new Label{Dock=DockStyle.Fill,Font=TypeFace(11,true),TextAlign=ContentAlignment.MiddleCenter};track.Controls.Add(phases[j],j,0);}
 TextStyle(build,9);frame.Controls.Add(build,0,3);
 var bar=Grid(4,0);frame.Controls.Add(bar,0,1);
 for(int i=0;i<4;i++){
 int id=i;bar.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,25));
 var t=tabs[i]=new Button{Cursor=i==0?Cursors.Hand:Cursors.Default,Margin=new Padding(3,2,3,7),TabStop=i==0,Enabled=i==0};
 if(i!=0)t.Paint+=(sender,args)=>{
 args.Graphics.Clear(t.BackColor);
 TextRenderer.DrawText(args.Graphics,t.Text,t.Font,t.ClientRectangle,muted,TextFormatFlags.HorizontalCenter|TextFormatFlags.VerticalCenter);
 };
 if(i==0)t.Click+=(s,e)=>{zone=id;chosen=0;DrawBoard();if(lists[chosen].Items.Count==0&&lists[3].Items.Count>0)ShowGroup(3);};
 bar.Controls.Add(t,i,0);}
 var area=Grid(2,0);area.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,213));area.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));frame.Controls.Add(area,0,4);
 nav=Grid(1,42,18,42,42,42,42,0);nav.Margin=new Padding(0,0,18,0);area.Controls.Add(nav,0,0);
 TextStyle(progressText,11,true);nav.Controls.Add(progressText,0,0);
 rail.Dock=DockStyle.Fill;rail.Margin=new Padding(3,0,3,13);fill.Dock=DockStyle.Left;rail.Controls.Add(fill);rail.Resize+=(s,e)=>{int total=0;foreach(var l in lists)if(l!=null)total+=l.Items.Count;if(total>0)fill.Width=rail.Width*lists[3].Items.Count/total;};nav.Controls.Add(rail,0,1);
 var stack=new Panel{Dock=DockStyle.Fill};area.Controls.Add(stack,1,0);
 content=Grid(1,50,0,90);content.Padding=new Padding(20,4,20,6);stack.Controls.Add(content);
 TextStyle(heading,15,true);content.Controls.Add(heading,0,0);
 var body=new Panel{Dock=DockStyle.Fill};content.Controls.Add(body,0,1);
 TextStyle(empty,12);empty.TextAlign=ContentAlignment.MiddleCenter;body.Controls.Add(empty);
 TextStyle(note,10);content.Controls.Add(note,0,2);
 for(int i=0;i<4;i++){
 int k=i;var h=heads[i]=new Label{Cursor=Cursors.Hand,Padding=new Padding(6,0,0,0),Margin=new Padding(0,2,0,2)};
 TextStyle(h,11,true);h.Click+=(s,e)=>ShowGroup(k);nav.Controls.Add(h,0,2+i);
 var list=lists[i]=new ListBox{Dock=DockStyle.Fill,BorderStyle=BorderStyle.None,IntegralHeight=false,ItemHeight=43,DrawMode=DrawMode.OwnerDrawFixed};
 body.Controls.Add(list);
 list.DrawItem+=(s,e)=>{if(e.Index<0||e.Index>=list.Items.Count)return;
 bool sel=(e.State&DrawItemState.Selected)!=0;
 using(var br=new SolidBrush(sel?(dark?Color.FromArgb(32,61,73):Color.FromArgb(212,241,233)):surface))e.Graphics.FillRectangle(br,e.Bounds);
 var f=(Entry)list.Items[e.Index];var r=e.Bounds;r.Inflate(-10,0);
 string tag=k==3?FinishedDate(f):f.provisional?"Provisional":f.implementation=="paused"?"Paused":f.test_status=="failed"?"Failed":f.implementation=="partial"?"Partial":"";
 if(tag!=""){TextRenderer.DrawText(e.Graphics,tag,build.Font,r,muted,TextFormatFlags.VerticalCenter|TextFormatFlags.Right);r.Width-=k==3?148:95;}
 TextRenderer.DrawText(e.Graphics,(k==0?(e.Index+1).ToString("00")+"    ":"")+f.name,Font,r,sel?accent:ForeColor,TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix);};
 list.SelectedIndexChanged+=(s,e)=>{if(list.SelectedItem!=null)Details((Entry)list.SelectedItem);};
 }
 usagePage=Grid(1,55,78,78,46,52,0);usagePage.Padding=new Padding(26,8,26,4);stack.Controls.Add(usagePage);
 var title=new Label{Text="Codex usage"};TextStyle(title,16,true);usagePage.Controls.Add(title,0,0);
 var scratch=Grid(3,0,0,0,0);UsageUI(scratch);
 int row=1;foreach(var l in new[]{quota,trend,speed}){TextStyle(l,12,l!=trend);usagePage.Controls.Add(l,0,row++);}
 var paceButtons=Grid(2,0);for(int i=0;i<2;i++)paceButtons.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));
 paceButtons.Controls.Add(slower,0,0);paceButtons.Controls.Add(faster,1,0);usagePage.Controls.Add(paceButtons,0,4);scratch.Dispose();
 var bottom=Grid(3,0);frame.Controls.Add(bottom,0,5);
 int pos=0;foreach(var b in new[]{refresh,jobs,prs}){bottom.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,33.33f));b.Margin=new Padding(3,13,3,0);bottom.Controls.Add(b,pos++,0);}
 refresh.Text="Refresh";jobs.Text="GitHub builds  ↗";prs.Text="Pull requests  ↗";
 refresh.Click+=(s,e)=>{nextUsage=next=DateTime.MinValue;RefreshBoard();};
 jobs.Click+=(s,e)=>Process.Start("https://github.com/atchoglogilbert5/JobApp/actions");
 prs.Click+=(s,e)=>Process.Start("https://github.com/atchoglogilbert5/JobApp/pulls");
 usageButton.Click+=(s,e)=>ShowGroup(chosen==6?0:6);
 pause.Text=File.Exists(gitPath("l3-paused"))?"Resume":"Pause";
 pause.Click+=(s,e)=>{var path=gitPath("l3-paused");if(File.Exists(path)){File.Delete(path);pause.Text="Pause";}else{File.WriteAllText(path,"Paused by user");pause.Text="Resume";}Local();StartCycle();};
 FormClosing+=(s,e)=>{if(syncing){e.Cancel=true;state.Text="Finishing sync before closing";}};
 toggle.Click+=(s,e)=>{dark=!dark;Theme();File.WriteAllText(pref,dark?"dark":"light");};
 dark=!File.Exists(pref)||File.ReadAllText(pref)!="light";Theme();
 DragUI();timer.Interval=1000;timer.Tick+=(s,e)=>RefreshBoard();Shown+=(s,e)=>{RefreshBoard();timer.Start();};
 }
 [STAThread]static void Main(string[] args){Application.EnableVisualStyles();var app=new Board();if(args.Length>0 && args[0]=="dates"){var dates=app.History();File.WriteAllText("dates-check.txt",dates.Count.ToString());return;}if(args.Length>0 && args[0]=="verify"){
 app.parallelId="";foreach(string c in new[]{"fetch","develop","localtest","done","push","uploaded","testing","merge","verify"}){
 if(!app.Report("123|"+c+"|firebase_shifts","123"))Environment.Exit(4);
 int count=0;foreach(var label in app.phases)if(label.Text.Contains("NOW"))count++;
 if(count!=1||app.Report("old|"+c+"|id","123"))Environment.Exit(5);
 }
 app.active=true;app.parallelId="other";app.Report("123|testing|firebase_shifts","123");
 if(app.Stage(new Entry{id="other"})!=1||app.Stage(new Entry{id="firebase_shifts"})!=2)Environment.Exit(17);
 app.parallelId="";app.Phase(-1,"Idle");foreach(var label in app.phases)if(label.Text.Contains("NOW"))Environment.Exit(6);
 var f=new Entry{id="firebase_shifts",implementation="not_implemented",test_status="not_tested"};
 if(!Compare(12,10,5).StartsWith("Slowing")||!Compare(20,10,5).StartsWith("Speeding")||!Compare(15,10,5).StartsWith("Steady"))Environment.Exit(8);var path=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"verified.txt");
 File.WriteAllText(path,"");
 for(int n=0;n<4;n++){
 app.active=true;app.workId=n==0||n==3?"":f.id;
 app.workStage=n;
 if(n==3){f.implementation="local";f.test_status="passed";f.test_evidence=new Evidence{stream_complete=true,run_id="1"};}
 if(app.Stage(f)!=n)Environment.Exit(1);
 File.AppendAllText(path,app.titles[n]+" ");
 }
 foreach(var d in new bool[]{false,true}){
 app.dark=d;app.Theme();
 app.zone=0;app.DrawBoard();
 for(int j=1;j<4;j++){app.tabs[j].PerformClick();if(app.tabs[j].Enabled||app.zone!=0)Environment.Exit(12);}
 for(int z=0;z<4;z++){app.zone=z;app.DrawBoard();int total=0;foreach(var list in app.lists)total+=list.Items.Count;
 if(total==0||total!=app.counts[z])Environment.Exit(10);
 if(z==0&&total>1){var last=(Entry)app.lists[0].Items[app.lists[0].Items.Count-1];if(app.MoveOrder(last,0)[0]!=last.id)Environment.Exit(16);}File.AppendAllText(path,app.tabs[z].Text+" ");}
 if((app.lists[0].BackColor.GetBrightness()<0.5)!=d)Environment.Exit(2);
 File.AppendAllText(path,app.toggle.Text+" ");
 }
 return;}if(args.Length>0 && args[0]=="live"){app.Shown+=(s,e)=>{var t=new Timer(){Interval=500};t.Tick+=(sender,ev)=>{if(!app.loading&&!app.reading){File.WriteAllText(Path.Combine(app.root,"..","live-check.txt"),app.meter.Text+" "+app.quota.Text+" "+app.trend.Text+" "+app.speed.Text);app.Close();}};t.Start();};Application.Run(app);return;}if(args.Length>0){app.DrawBoard();app.Local();File.WriteAllText(Path.Combine(app.root,"..","monitor-check.txt"),app.state.Text+app.heads[0].Text+app.heads[1].Text+app.heads[2].Text+app.heads[3].Text);return;}app.enabled=true;Application.Run(app);}
}
