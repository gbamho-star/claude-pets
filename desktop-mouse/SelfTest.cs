using System;using System.Collections;using System.Collections.Generic;using System.Reflection;
static class SelfTest{
 static object New(string t){return Activator.CreateInstance(Core.T(t),true);}
 static void Set(object o,string t,string f,object v){Core.F(t,f).SetValue(o,v);}
 static object L(double x0,double x1,double y,long owner,int kind){var l=New("Ledge");Set(l,"Ledge","X0",x0);Set(l,"Ledge","X1",x1);Set(l,"Ledge","Y",y);Set(l,"Ledge","Owner",owner);Set(l,"Ledge","Kind",Enum.ToObject(Core.T("Kind"),kind));Set(l,"Ledge","App","");return l;}
 static int bad=0;static void Ok(bool ok,string what){Console.WriteLine((ok?"PASS ":"FAIL ")+what);if(!ok)bad++;}
 // Does real tasks with Claude Code: selftest.exe live <folder for pictures> <seconds before Stop, 0 for never> <task> [<reply>...]
 static int Live(string[] a){
  System.Windows.Forms.Application.EnableVisualStyles();
  var w=new TaskWindow(line=>Console.WriteLine("BUBBLE "+line)){TopMost=true};w.Show();int at=3,shot=0;var sw=System.Diagnostics.Stopwatch.StartNew();double stop=double.Parse(a[2]);
  Action snap=()=>{using(var b=new System.Drawing.Bitmap(w.Width,w.Height)){using(var g=System.Drawing.Graphics.FromImage(b))g.CopyFromScreen(w.Location,System.Drawing.Point.Empty,w.Size);b.Save(System.IO.Path.Combine(a[1],"task"+(shot++)+".png"));}};
  w.Begin(a[at++]);var t=new System.Windows.Forms.Timer{Interval=200};bool isShot=false;
  t.Tick+=delegate{if(stop>0&&sw.Elapsed.TotalSeconds>stop){w.Quit();stop=0;}
   if(w.IsBusy){if(!isShot&&sw.Elapsed.TotalSeconds>4){snap();isShot=true;}return;}
   snap();if(at<a.Length)w.Begin(a[at++]);else{t.Stop();Console.WriteLine(w.Talk);System.Windows.Forms.Application.ExitThread();}};
  t.Start();System.Windows.Forms.Application.Run();Console.WriteLine("("+sw.Elapsed.TotalSeconds.ToString("F0")+" s)");return 0;}
 // Clicks "Give me a task..." in a whole second pet: selftest.exe menu <folder for the picture>
 static int Menu(string dir){
  System.Windows.Forms.Application.EnableVisualStyles();
  var app=(System.Windows.Forms.ApplicationContext)Activator.CreateInstance(Core.T("App"),true);new Runner(app);var w=Tasks.Add(app);int at=0;
  var items=((System.Windows.Forms.ContextMenuStrip)Core.F("App","menu").GetValue(app)).Items;
  var t=new System.Windows.Forms.Timer{Interval=1500};
  t.Tick+=delegate{if(at++==0){foreach(System.Windows.Forms.ToolStripItem i in items)Console.WriteLine("  "+(i.Text==""?"---":i.Text));w.TopMost=true;items[0].PerformClick();return;}
   Ok(w.Visible,"the menu item opens the task window");
   using(var b=new System.Drawing.Bitmap(w.Width,w.Height)){using(var g=System.Drawing.Graphics.FromImage(b))g.CopyFromScreen(w.Location,System.Drawing.Point.Empty,w.Size);b.Save(System.IO.Path.Combine(dir,"menu.png"));}
   var f=(System.Windows.Forms.ToolStripMenuItem)items[1];bool was=Steer.Follows;Func<bool> kept=()=>!"0".Equals(Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\PixelPet","FollowsMouse","1"));
   f.PerformClick();bool turned=Steer.Follows!=was&&f.Checked==Steer.Follows&&kept()==Steer.Follows;f.PerformClick();
   Ok(f.Text=="Follow my mouse"&&turned&&Steer.Follows==was&&kept()==was,"the follow switch turns, and is remembered");
   w.Close();Ok(!w.Visible&&!w.IsDisposed,"closing only hides it");
   t.Stop();items[items.Count-1].PerformClick();};
  t.Start();System.Windows.Forms.Application.Run(app);Ok(true,"Quit still quits");return bad;}
 [STAThread] static int Main(string[] args){if(args.Length==2&&args[0]=="menu")return Menu(args[1]);if(args.Length>3&&args[0]=="live")return Live(args);
  var world=New("World");var ls=(IList)Core.F("World","Ledges").GetValue(world);
  ls.Add(L(0,1920,1040,1,0));ls.Add(L(200,900,600,2,1));ls.Add(L(1000,1700,350,3,1));
  object a=Activator.CreateInstance(Core.T("Area"));Core.F("Area","L").SetValue(a,0.0);Core.F("Area","T").SetValue(a,0.0);Core.F("Area","R").SetValue(a,1920.0);Core.F("Area","B").SetValue(a,1080.0);
  ((IList)Core.F("World","Screens").GetValue(world)).Add(a);
  var step=Core.M("Brain","Step",Core.T("World"),typeof(double));var bx=Core.F("Brain","X");var by=Core.F("Brain","Y");var bs=Core.F("Brain","S");
  int chases=0,wrong=0,looks=0;bool timed=true;double began=0,ended=0,time=0;int starts=0;var kinds=new HashSet<string>();
  for(int seed=1;seed<=4;seed++){
   var r=new Random(seed);var brain=Activator.CreateInstance(Core.T("Brain"),BindingFlags.Instance|BindingFlags.Public|BindingFlags.NonPublic,null,new object[]{r},null);
   bs.SetValue(brain,3.0);bx.SetValue(brain,960.0);by.SetValue(brain,500.0);Core.F("Brain","Follows").SetValue(brain,true);
   var mates=(IList)Activator.CreateInstance(typeof(List<>).MakeGenericType(Core.T("Brain")));Core.F("Brain","Mates").SetValue(brain,mates);
   Core.M("Brain","Drop").Invoke(brain,null);
   var st=new Steer(brain,r);var m=new Mouse();double since=0;var sw=System.Diagnostics.Stopwatch.StartNew();
   for(int i=0;i<60*600;i++){double now=i/60.0;int k=i/300;double mx=60+(k*577)%1800,my=60+(k*331)%960;
    m.At(mx+(i/10)%2,my,now);bool was=st.IsChasing;st.Step(world,m,now,false);
    double d=Math.Sqrt(Math.Pow((double)bx.GetValue(brain)-mx,2)+Math.Pow((double)by.GetValue(brain)-my,2));
    if(!was&&st.IsChasing){since=now;}
    if(was&&!st.IsChasing){chases++;if(Math.Abs(now-since-15)>0.05)timed=false;}
    if(st.IsChasing&&i%300==0){began+=d;starts++;}if(st.IsChasing&&i%300==299)ended+=d;
    step.Invoke(brain,new object[]{world,1/60.0});
    kinds.Add(Core.F("Brain","Mode").GetValue(brain).ToString());
    var g=st.Look(m);string mode=Core.F("Brain","Mode").GetValue(brain).ToString();
    if(mode!="Nap"&&mode!="Cling"){looks++;double dx=m.X-(double)bx.GetValue(brain),dy=m.Y-((double)by.GetValue(brain)-22.5);
     if(g.Look*dx<0||g.Tilt*dy<0||(Math.Sqrt(dx*dx+dy*dy)>10&&g.Look==0&&g.Tilt==0))wrong++;}
   }time+=sw.Elapsed.TotalMilliseconds;}
  Console.WriteLine("chases in 40 min: "+chases+"; average distance to mouse "+(began/starts).ToString("F0")+" px -> "+(ended/starts).ToString("F0")+" px after 5 s; "+(time/144000).ToString("F3")+" ms a frame; did: "+string.Join(",",kinds));
  Ok(looks>100000&&wrong==0,"eyes always toward the mouse ("+looks+" frames, "+wrong+" wrong)");
  Ok(chases>=12&&chases<=40,"chases now and then");Ok(timed,"each lasts 15 s");Ok(ended<began*0.6,"he gets closer");
  {var r=new Random(9);var brain=Activator.CreateInstance(Core.T("Brain"),BindingFlags.Instance|BindingFlags.Public|BindingFlags.NonPublic,null,new object[]{r},null);
   bs.SetValue(brain,3.0);bx.SetValue(brain,960.0);by.SetValue(brain,500.0);Core.F("Brain","Mates").SetValue(brain,Activator.CreateInstance(typeof(List<>).MakeGenericType(Core.T("Brain"))));Core.M("Brain","Drop").Invoke(brain,null);
   var st=new Steer(brain,r);var m=new Mouse();int off=0,wrongEyes=0;bool stopped=false,wasChasing=false;double back=-1;
   for(int i=0;i<60*420;i++){double now=i/60.0;m.At(60+(i/300*577)%1800+(i/10)%2,60+(i/300*331)%960,now);
    if(!wasChasing&&st.IsChasing&&now<100){wasChasing=true;Steer.Follows=false;st.Step(world,m,now,false);stopped=!st.IsChasing;}
    if(i==60*400)Steer.Follows=true;
    st.Step(world,m,now,false);step.Invoke(brain,new object[]{world,1/60.0});
    if(!Steer.Follows){if(st.IsChasing)off++;var g=st.Look(m);if(g.Look*(m.X-(double)bx.GetValue(brain))<0)wrongEyes++;}
    if(now>=400&&back<0&&st.IsChasing)back=now-400;}
   Steer.Follows=true;
   Ok(wasChasing&&stopped&&off==0&&wrongEyes==0,"switched off, he stops at once and only watches");Ok(back>=0&&back<20,"switched on, he comes again");}
  var build=Core.M("Sprite","Build",Core.T("Pose"));object p=Activator.CreateInstance(Core.T("Pose"));
  Func<string> art=()=>{var o="";foreach(char[] c in (IEnumerable)build.Invoke(null,new[]{p}))o+=new string(c)+"\n";return o;};
  string plain=art();Face.Put(new Gaze{Eyes=0});string mid=art();Face.Put(new Gaze{Eyes=0,Look=1,Tilt=-1});string up=art();Face.Restore();
  Ok(plain==mid,"looking ahead is drawn exactly as the original");Ok(up!=plain,"looking up-right is drawn differently");Ok(art()==plain,"original pictures restored");
  int n=0;for(int e=0;e<4;e++)for(int l=-1;l<2;l++)for(int t=-1;t<2;t++)for(int q=0;q<3;q++){Core.F("Pose","Squash").SetValue(p,q);Face.Put(new Gaze{Eyes=e,Look=l,Tilt=t});art();n++;}Face.Restore();Ok(n==108,"every eye position draws");
  Console.WriteLine(up);
  var tm=typeof(System.Windows.Forms.Timer).GetField("onTimer",BindingFlags.NonPublic|BindingFlags.Instance);Ok(tm!=null,"timer hook is there");
  System.Runtime.CompilerServices.RuntimeHelpers.RunClassConstructor(typeof(Runner).TypeHandle);Ok(true,"every part of the original it needs was found");
  var rep=new Report();
  Ok(rep.Read("{\"type\":\"assistant\",\"session_id\":\"1f0326ae-54bf-480a-85f2-4b02e2230966\",\"message\":{\"content\":[{\"type\":\"tool_use\",\"name\":\"Bash\",\"input\":{\"description\":\"Make it\"}}]}}")=="Make it","a task's step is read");
  Ok(rep.Read("not json")==null&&rep.Read("[1]")==null&&rep.Read("{\"type\":\"assistant\",\"message\":null}")==null,"odd lines are skipped");
  rep.Read("{\"type\":\"result\",\"is_error\":false,\"result\":\"hi\",\"permission_denials\":[{}],\"session_id\":\"x & calc\"}");
  Ok(rep.Answer=="hi"&&!rep.IsError&&rep.Blocked==1&&rep.Session=="1f0326ae-54bf-480a-85f2-4b02e2230966","a task's answer is read, and a wrong session id is not");
  var talker=Activator.CreateInstance(Core.T("Brain"),BindingFlags.Instance|BindingFlags.Public|BindingFlags.NonPublic,null,new object[]{new Random(1)},null);
  Tasks.Say(talker,"Finished!");Ok(((string)Core.F("Brain","Line").GetValue(talker)??"").Contains("Finished!"),"he says it in his bubble");
  return bad;}
}
