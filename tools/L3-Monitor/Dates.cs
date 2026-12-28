using System;
using System.IO;
using System.Web.Script.Serialization;
using System.Collections.Generic;
using System.Threading.Tasks;
partial class Board {
 Dictionary<string,DateTime> firstPass=new Dictionary<string,DateTime>();
 string historyHead="";
 bool historyBusy;
 Dictionary<string,DateTime> History(){
 var map=new Dictionary<string,DateTime>();
 var commits=Run("git.exe","log --reverse --first-parent --format=%H%x20%ct origin/main -- features.json");
 foreach(var row in commits.Split((char)10)){
 var parts=row.Trim().Split(' ');
 var tracker=new JavaScriptSerializer().Deserialize<Tracker>(Run("git.exe","show "+parts[0]+":features.json"));
 foreach(var f in tracker.features){
 var e=f.test_evidence;
 if(f.implementation=="local"&&f.test_status=="passed"&&e!=null&&e.stream_complete&&!String.IsNullOrEmpty(e.run_id)&&!map.ContainsKey(f.id))
 map.Add(f.id,DateTimeOffset.FromUnixTimeSeconds(long.Parse(parts[1])).LocalDateTime);
 }}
 return map;
 }
 async void UpdateDates(){
 if(historyBusy)return;
 historyBusy=true;
 try{
 var head=await Task.Run(()=>Run("git.exe","rev-parse origin/main"));
 if(head!=historyHead){
 firstPass=await Task.Run(()=>History());historyHead=head;lists[3].Invalidate();
 if(chosen==3&&lists[3].SelectedItem!=null)Details((Entry)lists[3].SelectedItem);
 }
 }catch{}finally{historyBusy=false;}
 }
 string FinishedDate(Entry f){
 DateTime when;
 return firstPass.TryGetValue(f.id,out when)?when.ToString("dd MMM yyyy  HH:mm"):historyBusy?"Loading…":"Date unavailable";
 }
}
