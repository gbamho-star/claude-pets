// Runs the original PixelPet.exe (kept inside this one, unchanged) and adds two
// things: his eyes stay on the mouse, and now and then he chases it for 15 s.
// Tasks.cs adds the tasks in his right-click menu.
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("PixelPet")]
[assembly: AssemblyVersion("1.3.0.0")]

// The few private parts of the original this needs. A missing one stops the
// start with a clear message, never half way through.
static class Core {
  const BindingFlags All = BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance | BindingFlags.Static;
  public static readonly Assembly Pet = Load();
  static Assembly Load() {
    using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("PixelPet.original")) {
      var b = new byte[s.Length];
      for (int at = 0; at < b.Length; ) at += s.Read(b, at, b.Length - at);
      return Assembly.Load(b);
    }
  }
  public static Type T(string name) { return Pet.GetType("PixelPet." + name, true); }
  public static FieldInfo F(string type, string name) {
    var f = T(type).GetField(name, All);
    if (f == null) throw new MissingFieldException(type, name);
    return f;
  }
  public static MethodInfo M(string type, string name, params Type[] args) {
    var m = T(type).GetMethod(name, All, null, args, null);
    if (m == null) throw new MissingMethodException(type, name);
    return m;
  }
}

sealed class Gaze {
  public int Eyes, Look, Tilt;
  public string Key { get { return Eyes + "," + Look + "," + Tilt; } }
}

// The eyes are drawn from two shared pictures, the body and the eyes. While he
// is drawn the body holds eyes already turned, and the eye picture is blank.
static class Face {
  static readonly FieldInfo body = Core.F("Sprite", "Body"), art = Core.F("Sprite", "EyeArt");
  static readonly string[] Body0 = (string[])body.GetValue(null);
  static readonly string[][] Art0 = (string[][])art.GetValue(null);
  static readonly string[][] Blank = MakeBlank();
  static string[][] MakeBlank() {
    var b = new string[Art0.Length][];
    for (int i = 0; i < b.Length; i++) b[i] = new[] { "..." };
    return b;
  }
  public static void Put(Gaze g) {
    var rows = new char[Body0.Length][];
    for (int i = 0; i < rows.Length; i++) rows[i] = Body0[i].ToCharArray();
    foreach (int x in new[] { 2, 7 })
      for (int r = 0; r < Art0[g.Eyes].Length; r++)
        for (int c = 0; c < Art0[g.Eyes][r].Length; c++)
          if (Art0[g.Eyes][r][c] != '.') rows[1 + g.Tilt + r][x + g.Look + c] = Art0[g.Eyes][r][c];
    body.SetValue(null, Array.ConvertAll(rows, r => new string(r)));
    art.SetValue(null, Blank);
  }
  public static void Restore() { body.SetValue(null, Body0); art.SetValue(null, Art0); }
}

sealed class Mouse {
  public double X, Y, MovedAt = -100;
  public bool IsKnown;
  public void At(double x, double y, double now) {
    if (IsKnown && x == X && y == Y) return;
    if (IsKnown) MovedAt = now;
    X = x; Y = y; IsKnown = true;
  }
}

// One pet's eyes and his chases.
sealed class Steer {
  public const double ChaseFor = 15;
  const int Idle = 0, Walk = 1, Nap = 9, Cling = 13;
  static readonly FieldInfo X = B("X"), Y = B("Y"), S = B("S"), Dir = B("Dir"), Mode = B("Mode"), On = B("On"),
    WalkTo = B("walkTo"), Runs = B("runs"), Sits = B("sitsAfter"), ModeFor = B("ModeFor"), ModeEnds = B("ModeEnds"),
    Ignored = B("ignored"), Ledges = Core.F("World", "Ledges"), LedgeY = Core.F("Ledge", "Y"),
    PEyes = Core.F("Pose", "Eyes"), PLook = Core.F("Pose", "Look");
  static readonly MethodInfo pose = Core.M("Brain", "Pose"), isFree = Core.M("Brain", "get_IsFree"),
    walkTo = Core.M("Brain", "WalkTo", typeof(double), typeof(bool), typeof(bool)),
    go = Core.M("Brain", "Go", Core.T("Ledge"), typeof(double)),
    clamp = Core.M("Brain", "Clamp", Core.T("Ledge"), typeof(double)),
    same = Core.M("Brain", "Same", Core.T("Ledge"), Core.T("Ledge")),
    rest = Core.M("Brain", "Rest", typeof(double), typeof(double));
  static FieldInfo B(string name) { return Core.F("Brain", name); }

  readonly object brain;
  readonly Random random;
  double next = -1, ends = -1, nextLeap;
  public Steer(object brain, Random random) { this.brain = brain; this.random = random; }
  public bool IsChasing { get; private set; }
  // "Follow my mouse" in the menu. His eyes stay on it either way.
  public static bool Follows = true;

  static double D(FieldInfo f, object o) { return (double)f.GetValue(o); }

  // Which way to look, in eight directions.
  public Gaze Look(Mouse mouse) {
    object p = pose.Invoke(brain, null);
    var g = new Gaze { Eyes = Convert.ToInt32(PEyes.GetValue(p)), Look = (int)PLook.GetValue(p) };
    int mode = Convert.ToInt32(Mode.GetValue(brain));
    // Asleep his eyes are shut; on a wall he is drawn on his side.
    if (!mouse.IsKnown || mode == Nap || mode == Cling) return g;
    double s = D(S, brain), dx = mouse.X - D(X, brain), dy = mouse.Y - (D(Y, brain) - 7.5 * s);
    double far = Math.Sqrt(dx * dx + dy * dy);
    g.Look = Way(dx, far, s); g.Tilt = Way(dy, far, s);
    return g;
  }
  static int Way(double d, double far, double s) { return far < 2.5 * s || Math.Abs(d) < far * 0.38 ? 0 : Math.Sign(d); }

  public void Step(object world, Mouse mouse, double now, bool isHidden) {
    if (!mouse.IsKnown) return;
    if (next < 0) next = now + 20 + random.NextDouble() * 40;
    if (now - mouse.MovedAt < 1) Ignored.SetValue(brain, 0.0);
    // Busy: held, opening something, building, climbing or in a fight.
    bool canMove = !isHidden && (bool)isFree.Invoke(brain, null);
    if (!Follows) {
      if (IsChasing && canMove) rest.Invoke(brain, new object[] { 0.8, 3.5 });
      IsChasing = false;
      next = now; // Turned on again, he comes at once.
      return;
    }
    if (!IsChasing) {
      if (!canMove || now < next || now - mouse.MovedAt > 5) return;
      IsChasing = true; ends = now + ChaseFor; nextLeap = 0;
      next = ends + 45 + random.NextDouble() * 75;
    }
    if (now >= ends) {
      IsChasing = false;
      if (canMove) rest.Invoke(brain, new object[] { 0.8, 3.5 });
      return;
    }
    if (canMove) Chase(world, mouse, now);
  }

  double Far(object ledge, Mouse m) {
    double dx = (double)clamp.Invoke(brain, new[] { ledge, (object)m.X }) - m.X, dy = D(LedgeY, ledge) - m.Y;
    return Math.Sqrt(dx * dx + dy * dy);
  }
  void Chase(object world, Mouse m, double now) {
    double s = D(S, brain);
    object on = On.GetValue(brain);
    // Somewhere much nearer to stand: he hops, swings or digs his way there.
    if (now >= nextLeap) {
      nextLeap = now + 0.6;
      object best = null; double least = Far(on, m) - 30 * s;
      foreach (object l in (IEnumerable)Ledges.GetValue(world)) {
        double far = Far(l, m);
        if (far < least && !(bool)same.Invoke(null, new[] { l, on })) { best = l; least = far; }
      }
      if (best != null) {
        go.Invoke(brain, new[] { best, clamp.Invoke(brain, new[] { best, (object)m.X }) });
        return;
      }
    }
    double to = (double)clamp.Invoke(brain, new[] { on, (object)m.X }), gap = to - D(X, brain);
    bool walks = Convert.ToInt32(Mode.GetValue(brain)) == Walk;
    if (Math.Abs(gap) > (walks ? 1 : 8) * s) {
      if (!walks || !(bool)Runs.GetValue(brain)) walkTo.Invoke(brain, new object[] { to, true, false });
      WalkTo.SetValue(brain, to); Sits.SetValue(brain, false);
    } else {
      // Beside it: he waits there and does not wander off.
      if (Convert.ToInt32(Mode.GetValue(brain)) != Idle) rest.Invoke(brain, new object[] { 1.0, 1.0 });
      ModeEnds.SetValue(brain, D(ModeFor, brain) + 1);
    }
  }
}

sealed class Runner {
  [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
  [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
  sealed class Seen { public Steer Steer; public string Drawn = ""; }

  static readonly FieldInfo pals = Core.F("App", "pals"), world = Core.F("App", "world"), duel = Core.F("App", "duel"),
    hidden = Core.F("App", "isHidden"), eyes = Core.F("App", "eyes"), timer = Core.F("App", "timer"),
    palBrain = Core.F("Pal", "Brain"), shown = Core.F("Pal", "shown");
  static readonly MethodInfo draw = Core.M("Pal", "Draw"), full = Core.M("Eyeball", "get_IsFullscreen"),
    fights = Core.M("Brain", "get_IsFighting");
  readonly object app;
  readonly Action tick;
  readonly Dictionary<object, Seen> seen = new Dictionary<object, Seen>();
  readonly System.Diagnostics.Stopwatch watch = System.Diagnostics.Stopwatch.StartNew();
  readonly Random random = new Random();
  readonly Mouse mouse = new Mouse();

  public Runner(object app) {
    this.app = app;
    tick = (Action)Delegate.CreateDelegate(typeof(Action), app, Core.M("App", "Tick"));
    // His own timer keeps the time, so Quit still stops everything.
    var t = (System.Windows.Forms.Timer)timer.GetValue(app);
    var handler = typeof(System.Windows.Forms.Timer).GetField("onTimer", BindingFlags.NonPublic | BindingFlags.Instance);
    if (handler == null) throw new MissingFieldException("Timer", "onTimer");
    handler.SetValue(t, null);
    t.Tick += delegate { Tick(); };
  }

  void Tick() {
    double now = watch.Elapsed.TotalSeconds;
    POINT p;
    if (GetCursorPos(out p)) mouse.At(p.X, p.Y, now);
    bool isHidden = (bool)hidden.GetValue(app) || (bool)full.Invoke(eyes.GetValue(app), null);
    var all = new List<object>();
    foreach (object pal in (IEnumerable)pals.GetValue(app)) all.Add(pal);
    foreach (object pal in all) {
      Seen s;
      if (!seen.TryGetValue(pal, out s)) seen[pal] = s = new Seen { Steer = new Steer(palBrain.GetValue(pal), random) };
      s.Steer.Step(world.GetValue(app), mouse, now, isHidden);
    }
    foreach (object gone in new List<object>(seen.Keys)) if (!all.Contains(gone)) seen.Remove(gone);

    try {
      // A fight draws its own pets, with the plain pictures.
      string used = "plain";
      if (duel.GetValue(app) == null && all.Count > 0) {
        var g = seen[all[0]].Steer.Look(mouse);
        Face.Put(g); used = g.Key;
      }
      var before = new Dictionary<object, string>();
      foreach (object pal in all) before[pal] = (string)shown.GetValue(pal);
      tick();
      if (isHidden) return;
      foreach (object pal in all) {
        if (!((IList)pals.GetValue(app)).Contains(pal) || (bool)fights.Invoke(palBrain.GetValue(pal), null)) continue;
        var s = seen[pal];
        if ((string)shown.GetValue(pal) != before[pal]) s.Drawn = used;
        var g = s.Steer.Look(mouse);
        if (g.Key == s.Drawn) continue;
        Face.Put(g);
        shown.SetValue(pal, "");
        draw.Invoke(pal, null);
        s.Drawn = g.Key;
      }
    } finally { Face.Restore(); }
  }
}

static class Program {
  [STAThread]
  static void Main() {
    bool isFirst;
    // The original's own name, so the two never run side by side.
    using (new Mutex(true, "PixelPet.Desktop", out isFirst)) {
      if (!isFirst) return;
      Application.EnableVisualStyles();
      var app = (ApplicationContext)Activator.CreateInstance(Core.T("App"), true);
      new Runner(app);
      var tasks = Tasks.Add(app);
      Application.Run(app);
      tasks.Quit();
    }
  }
}
