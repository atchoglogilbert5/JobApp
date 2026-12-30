using System;
using System.IO;
using System.Drawing;
using System.Windows.Forms;
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Text;
partial class Board {
 Label meter=new Label();
 bool sending,dirty;
 Point down;
 Entry dragged;
 DateTime saveAt=DateTime.MaxValue;
 const string endpoint="api repos/atchoglogilbert5/JobApp/contents/priority.txt";
 string[] Order(){
 return File.Exists(gitPath("l3-priority"))?File.ReadAllLines(gitPath("l3-priority")):new string[0];}
 void OrderRows(){
 var order=new List<string>(Order());
 var list=lists[0];var items=new List<Entry>();
 foreach(Entry f in list.Items)items.Add(f);
 items.Sort((a,b)=>{int x=order.IndexOf(a.id),y=order.IndexOf(b.id);return (x<0?int.MaxValue:x).CompareTo(y<0?int.MaxValue:y);});
 list.Items.Clear();list.Items.AddRange(items.ToArray());}
 string[] MoveOrder(Entry f,int to){
 var list=lists[0];var result=new List<string>();
 foreach(Entry row in list.Items)if(row!=f)result.Add(row.id);
 result.Insert(Math.Min(result.Count,Math.Max(0,to)),f.id);
 foreach(var id in Order())if(!result.Contains(id))result.Add(id);
 return result.ToArray();}
 void DragUI(){
 var l=lists[0];l.AllowDrop=true;
 l.MouseDown+=(s,e)=>{down=e.Location;int i=l.IndexFromPoint(down);dragged=i<0?null:(Entry)l.Items[i];};
 l.MouseMove+=(s,e)=>{if(e.Button!=MouseButtons.Left||dragged==null||Math.Abs(e.Y-down.Y)<5)return;
 l.DoDragDrop(dragged,DragDropEffects.Move);dragged=null;};
 l.DragOver+=(s,e)=>{if(dragged==null)return;
 var p=l.PointToClient(new Point(e.X,e.Y));
 e.Effect=DragDropEffects.Move;
 if(p.Y<16&&l.TopIndex>0)l.TopIndex--;
 if(p.Y>l.Height-16&&l.TopIndex<l.Items.Count-1)l.TopIndex++;
 int idx=l.IndexFromPoint(p);if(idx>=0)l.SelectedIndex=idx;};
 l.DragDrop+=(s,e)=>{if(dragged==null||!l.Items.Contains(dragged))return;
 int idx=l.IndexFromPoint(l.PointToClient(new Point(e.X,e.Y)));if(idx<0)idx=l.Items.Count-1;
 if(idx==l.Items.IndexOf(dragged))return;
 var order=MoveOrder(dragged,idx);
 File.WriteAllText(gitPath("l3-priority"),string.Join("\n",order)+"\n",new UTF8Encoding(false));
 File.WriteAllText(gitPath("l3-order-pending"),"pending");
 OrderRows();l.SelectedItem=dragged;note.Text="Saving priority to GitHub…";dirty=true;saveAt=DateTime.Now.AddSeconds(2);};
 dirty=File.Exists(gitPath("l3-order-pending"));if(dirty)saveAt=DateTime.Now;
 }
 async void SaveOrder(){
 if(!enabled||sending||!dirty||DateTime.Now<saveAt)return;
 sending=true;
 try{
 var path=gitPath("l3-priority");var shaFile=gitPath("l3-priority-sha");
 string sha=File.ReadAllText(shaFile).Trim();
 if(!System.Text.RegularExpressions.Regex.IsMatch(sha,"^[0-9a-f]{40}$"))throw new IOException();
 var text=File.ReadAllText(path);
 string body=Convert.ToBase64String(Encoding.UTF8.GetBytes(text));
 var updated=await Task.Run(()=>Run("gh.exe",endpoint+" -X PUT -f branch=l3-priorities -f message=Reorder-features -f content="+body+" -f sha="+sha+" --jq .content.sha"));
 if(!System.Text.RegularExpressions.Regex.IsMatch(updated,"^[0-9a-f]{40}$"))throw new IOException();
 File.WriteAllText(shaFile,updated);
 if(text==File.ReadAllText(path)){File.Delete(gitPath("l3-order-pending"));dirty=false;note.Text="Priority saved to GitHub. The next eligible feature starts first.";}
 }catch{note.Text="Priority saved locally. GitHub sync failed. Check the priority branch.";saveAt=DateTime.Now.AddMinutes(2);}
 finally{sending=false;}
 }
}
