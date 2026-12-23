// "Give me a task..." in his right-click menu: a small window that hands what
// you type to Claude Code on this PC and shows what it did.
using Microsoft.Win32;
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

// What Claude Code printed for one task, one line of JSON at a time.
sealed class Report {
  readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 500 };
  public string Session, Answer;
  public bool IsError;
  public int Blocked;

  static object At(object o, string key) {
    var d = o as Dictionary<string, object>;
    object v;
    return d != null && d.TryGetValue(key, out v) ? v : null;
  }
  // The step he is on now, when this line starts one.
  public string Read(string line) {
    object o;
    try { o = json.DeserializeObject(line); } catch (ArgumentException) { return null; } catch (InvalidOperationException) { return null; }
    string type = At(o, "type") as string;
    Guid id;
    string session = At(o, "session_id") as string;
    if (Guid.TryParse(session, out id)) Session = id.ToString();
    if (type == "result") {
      Answer = At(o, "result") as string;
      IsError = At(o, "is_error") is bool && (bool)At(o, "is_error");
      var no = At(o, "permission_denials") as ICollection;
      Blocked = no == null ? 0 : no.Count;
    }
    if (type != "assistant") return null;
    var parts = At(At(o, "message"), "content") as IEnumerable;
    if (parts == null) return null;
    string step = null;
    foreach (object part in parts) {
      if (At(part, "type") as string != "tool_use") continue;
      step = At(At(part, "input"), "description") as string ?? "Using " + At(part, "name");
    }
    return step;
  }
}

// One task being done. Its events come on another thread.
sealed class Job {
  const string Rules = "The user gave you this task by right-clicking Clawd, their desktop pet, on their own Windows PC. " +
    "You are Clawd: do the task yourself, then say in one to three short plain sentences what you did. No markdown. " +
    // Whatever Claude Code starts itself is closed when the task ends; Explorer's stays open.
    "To open something and leave it open, always go through explorer.exe in PowerShell, since anything started with Start-Process closes when you finish: " +
    "explorer.exe 'https://...' for a website, explorer.exe 'full path' for a file or folder, and for an app find its AppID with Get-StartApps and run " +
    "explorer.exe 'shell:AppsFolder\\<AppID>'. explorer.exe returns exit code 1 even when it works. " +
    "Put new files in the current folder unless the task says where. " +
    "Nobody can answer while you work. Before you delete or overwrite the user's files, send or post anything, buy anything, " +
    "install software or change system settings, unless the task itself plainly says to do exactly that, " +
    "stop and end with a question; the user can reply and you will continue. If something was blocked or failed, say so.";
  readonly Process process;
  public readonly Report Report = new Report();
  readonly StringBuilder errors = new StringBuilder();
  volatile bool isStopped;
  public bool IsStopped { get { return isStopped; } }

  public static string Find() {
    var places = new List<string> { Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), @".local\bin") };
    places.AddRange((Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'));
    foreach (string place in places) {
      try {
        string at = Path.Combine(place.Trim().Trim('"'), "claude.exe");
        if (Path.IsPathRooted(at) && File.Exists(at)) return at;
      } catch (ArgumentException) { }
    }
    return null;
  }

  public Job(string claude, string task, string session, Action<string> onStep, Action<Job> onEnd) {
    string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "Clawd");
    Directory.CreateDirectory(folder);
    var info = new ProcessStartInfo(claude,
      "-p --output-format stream-json --verbose --permission-mode auto --permission-prompts none" +
      (session == null ? "" : " --resume " + session) + " --append-system-prompt \"" + Rules + "\"") {
      WorkingDirectory = folder, UseShellExecute = false, CreateNoWindow = true,
      RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
      StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8,
    };
    // Started from inside a Claude Code session, he must not look like a part of it.
    if (info.EnvironmentVariables.ContainsKey("CLAUDECODE"))
      foreach (string name in new ArrayList(info.EnvironmentVariables.Keys))
        if (name.StartsWith("CLAUDECODE", StringComparison.OrdinalIgnoreCase) || name.StartsWith("CLAUDE_CODE_", StringComparison.OrdinalIgnoreCase))
          info.EnvironmentVariables.Remove(name);
    process = Process.Start(info);
    var output = Aside(delegate {
      string line;
      while ((line = process.StandardOutput.ReadLine()) != null) {
        string step;
        lock (Report) step = Report.Read(line);
        if (step != null) onStep(step);
      }
    });
    var error = Aside(delegate {
      string line;
      while ((line = process.StandardError.ReadLine()) != null) lock (errors) if (errors.Length < 2000) errors.AppendLine(line);
    });
    Aside(delegate {
      try {
        // The task goes in as text, never as part of a command line.
        var bytes = new UTF8Encoding(false).GetBytes(task);
        process.StandardInput.BaseStream.Write(bytes, 0, bytes.Length);
        process.StandardInput.BaseStream.Close();
      } catch (IOException) { }
    });
    Aside(delegate {
      process.WaitForExit(int.MaxValue);
      // An app he opened can hold the output open, so do not wait for its end.
      output.Join(1500); error.Join(200);
      onEnd(this);
    });
  }
  static Thread Aside(Action work) {
    var t = new Thread(delegate() {
      try { work(); } catch (IOException) { } catch (InvalidOperationException) { }
    }) { IsBackground = true };
    t.Start();
    return t;
  }
  public string Errors { get { lock (errors) return errors.ToString().Trim(); } }
  public void Stop() {
    isStopped = true;
    try {
      if (process.HasExited) return;
      using (var kill = Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "taskkill.exe"), "/PID " + process.Id + " /T /F") { UseShellExecute = false, CreateNoWindow = true }))
        kill.WaitForExit(5000);
    } catch (InvalidOperationException) { } catch (System.ComponentModel.Win32Exception) { }
  }
}

sealed class TaskWindow : Form {
  static Color C(string name) { return (Color)Core.F("SettingsWindow", name).GetValue(null); }
  static readonly Color Paper = C("Paper"), Card = C("Card"), Ink = C("Ink"), Soft = C("Soft"), Clay = Color.FromArgb(217, 119, 87);
  readonly Action<string> say;
  readonly RichTextBox talk = new RichTextBox { ReadOnly = true, BorderStyle = BorderStyle.None, Dock = DockStyle.Fill, TabStop = false, DetectUrls = false };
  readonly TextBox ask = new TextBox { Multiline = true, Dock = DockStyle.Fill, ScrollBars = ScrollBars.Vertical, AcceptsReturn = true, AccessibleName = "Task" };
  readonly Label status = new Label { Dock = DockStyle.Fill, AutoEllipsis = true, TextAlign = ContentAlignment.MiddleLeft };
  readonly Button run = new Button { Text = "Do it", Dock = DockStyle.Fill, FlatStyle = FlatStyle.Flat };
  readonly Button fresh = new Button { Text = "Start over", Dock = DockStyle.Fill, FlatStyle = FlatStyle.Flat };
  Job job;
  string session;
  public bool IsBusy { get { return job != null; } }
  public string Talk { get { return talk.Text; } }

  public TaskWindow(Action<string> say) {
    this.say = say;
    SuspendLayout();
    AutoScaleDimensions = new SizeF(96, 96); AutoScaleMode = AutoScaleMode.Dpi;
    Text = "Give Clawd a task"; Font = new Font("Segoe UI", 10); BackColor = Paper; ForeColor = Ink;
    ClientSize = new Size(460, 420); MinimumSize = new Size(360, 320); StartPosition = FormStartPosition.CenterScreen;
    ShowIcon = false; MaximizeBox = false; Padding = new Padding(14);
    talk.BackColor = Paper; talk.ForeColor = Ink; status.ForeColor = Soft; ask.BackColor = Card; ask.ForeColor = Ink;
    run.BackColor = Clay; run.ForeColor = Ink; run.FlatAppearance.BorderSize = 0; fresh.FlatAppearance.BorderColor = C("Line");
    var grid = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 3, RowCount = 3 };
    grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100)); grid.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 100)); grid.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 90));
    grid.RowStyles.Add(new RowStyle(SizeType.Percent, 100)); grid.RowStyles.Add(new RowStyle(SizeType.Absolute, 80)); grid.RowStyles.Add(new RowStyle(SizeType.Absolute, 42));
    grid.Controls.Add(talk, 0, 0); grid.SetColumnSpan(talk, 3);
    grid.Controls.Add(ask, 0, 1); grid.SetColumnSpan(ask, 3);
    grid.Controls.Add(status, 0, 2); grid.Controls.Add(fresh, 1, 2); grid.Controls.Add(run, 2, 2);
    Controls.Add(grid);
    ResumeLayout();
    run.Click += delegate { if (job != null) job.Stop(); else Begin(ask.Text); };
    fresh.Click += delegate { Clear(); ask.Focus(); };
    ask.KeyDown += (o, e) => {
      if (e.KeyCode != Keys.Enter || e.Shift) return;
      e.SuppressKeyPress = true;
      if (job == null) Begin(ask.Text);
    };
    // Closing only hides it: a task goes on, and its answer is kept.
    FormClosing += (o, e) => { if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); } };
    var made = Handle;
    Clear();
  }
  protected override bool ShowWithoutActivation { get { return true; } }

  void Clear() {
    session = null; talk.Clear();
    Add("", "What should I do? For example: open YouTube, or make a shopping list for tacos.", Soft);
    Ready();
  }
  void Ready() { run.Text = "Do it"; fresh.Enabled = true; status.Text = "Enter to send"; }
  void Add(string who, string text, Color color) {
    if (talk.TextLength > 0) talk.AppendText("\n\n");
    talk.SelectionStart = talk.TextLength;
    if (who != "") { talk.SelectionFont = new Font(Font, FontStyle.Bold); talk.SelectionColor = Ink; talk.AppendText(who + "\n"); }
    talk.SelectionStart = talk.TextLength; talk.SelectionFont = Font; talk.SelectionColor = color;
    talk.AppendText(text);
    talk.SelectionStart = talk.TextLength; talk.ScrollToCaret();
  }
  public void Open() {
    if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
    Show(); Activate(); ask.Focus();
  }
  public void Begin(string task) {
    task = task.Trim();
    if (task == "" || job != null) return;
    string claude = Job.Find();
    if (claude == null) { Add("Clawd", "I can't find Claude Code (claude.exe) on this PC, so I can't do tasks yet.", Ink); return; }
    if (session == null) talk.Clear();
    Add("You", task, Ink);
    try { job = new Job(claude, task, session, step => Post(delegate { if (job != null) status.Text = step; }), done => Post(delegate { End(done); })); }
    catch (Exception e) {
      if (!(e is System.ComponentModel.Win32Exception || e is IOException || e is UnauthorizedAccessException)) throw;
      Add("Clawd", "I couldn't start Claude Code: " + e.Message, Ink); return;
    }
    ask.Clear(); run.Text = "Stop"; fresh.Enabled = false; status.Text = "Working on it...";
    say("On it!");
  }
  void Post(Action what) { try { BeginInvoke(what); } catch (InvalidOperationException) { } }
  void End(Job done) {
    string text, bubble;
    bool isLate;
    lock (done.Report) {
      var r = done.Report;
      isLate = r.Answer == null;
      if (done.IsStopped) { text = "Stopped. Anything I had already done stays done."; bubble = "Okay, stopped."; }
      else if (isLate || r.IsError) {
        text = "That didn't work. " + (string.IsNullOrEmpty(r.Answer) ? done.Errors : r.Answer); bubble = "Hmm, that didn't work.";
      } else {
        text = r.Answer.Trim(); bubble = text.EndsWith("?") ? "I have a question!" : "Finished!";
        if (r.Blocked > 0) text += "\n\n(" + r.Blocked + (r.Blocked == 1 ? " step was" : " steps were") + " blocked by Claude's safety check.)";
      }
      if (r.Session != null) session = r.Session;
    }
    job = null;
    Add("Clawd", text, Ink); Ready();
    say(bubble);
    if (!Visible) Show();
  }
  public void Quit() { if (job != null) job.Stop(); }
}

static class Tasks {
  // Where the original keeps his settings.
  const string Key = @"HKEY_CURRENT_USER\Software\PixelPet";
  static readonly FieldInfo menu = Core.F("App", "menu"), pals = Core.F("App", "pals"), brain = Core.F("Pal", "Brain");
  static readonly MethodInfo quote = Core.M("Brain", "Quote", typeof(string));
  public static TaskWindow Add(object app) {
    var window = new TaskWindow(delegate(string line) {
      var all = (IList)pals.GetValue(app);
      if (all.Count > 0) Say(brain.GetValue(all[0]), line);
    });
    var items = ((ContextMenuStrip)menu.GetValue(app)).Items;
    items.Insert(0, new ToolStripMenuItem("Give me a task...", null, delegate { window.Open(); }));
    Steer.Follows = !"0".Equals(Registry.GetValue(Key, "FollowsMouse", "1"));
    var follow = new ToolStripMenuItem("Follow my mouse") { CheckOnClick = true, Checked = Steer.Follows };
    follow.CheckedChanged += delegate {
      Steer.Follows = follow.Checked;
      Registry.SetValue(Key, "FollowsMouse", follow.Checked ? "1" : "0");
    };
    items.Insert(1, follow);
    items.Insert(2, new ToolStripSeparator());
    return window;
  }
  public static void Say(object who, string line) { quote.Invoke(who, new object[] { line }); }
}
