// Clawd for the Mac desktop: walks on your windows and above the Dock, keeps
// his eyes on the mouse, chases it now and then, and does tasks with Claude
// Code from his right-click menu. Fan art for personal use.
import AppKit

// MARK: - Picture

let bodyArt = [
  ".bbbbbbbbbb.",
  ".bbbbbbbbbb.",
  ".bbbbbbbbbb.",
  ".bbbbbbbbbb.",
  "bbbbbbbbbbbb",
  "bbbbbbbbbbbb",
  ".bbbbbbbbbb.",
]
enum Eyes { case open, shut, wide }
enum Feet { case stand, stepA, stepB, sit, air }

struct Pose: Equatable {
  var eyes = Eyes.open
  var feet = Feet.stand
  var look = 0  // -1 left, 1 right
  var tilt = 0  // -1 up, 1 down
}

func picture(_ pose: Pose) -> [[Character]] {
  var rows: [[Character]] = bodyArt.map { Array($0) }
  let eye: [String]
  switch pose.eyes {
  case .open: eye = [".k.", ".k.", "..."]
  case .shut: eye = ["...", "kkk", "..."]
  case .wide: eye = ["kk.", "kk.", "..."]
  }
  for left in [2, 7] {
    for (r, line) in eye.enumerated() {
      for (c, ch) in Array(line).enumerated() where ch != "." {
        rows[1 + pose.tilt + r][left + pose.look + c] = ch
      }
    }
  }
  let feet: [String]
  switch pose.feet {
  case .stand: feet = ["..b.b..b.b..", "..b.b..b.b.."]
  case .stepA: feet = ["..b.b..b.b..", "....b....b.."]
  case .stepB: feet = ["..b.b..b.b..", "..b....b...."]
  case .sit: feet = [".bb.b..b.bb."]
  case .air: feet = [".b..b..b..b."]
  }
  for line in feet { rows.append(Array(line)) }
  return rows
}

// MARK: - Behaviour. Points on the screen, y going up.

struct Ledge {
  var x0: Double
  var x1: Double
  var y: Double
  var owner: Int  // a window's number, or below zero for the bottom of a screen
}

struct Mouse {
  var x = 0.0
  var y = 0.0
  var movedAt = -100.0
  var isKnown = false
  mutating func at(_ newX: Double, _ newY: Double, now: Double) {
    if isKnown && newX == x && newY == y { return }
    if isKnown { movedAt = now }
    x = newX
    y = newY
    isKnown = true
  }
}

final class Brain {
  enum Mode { case idle, walk, sit, fall, hop, held }
  static let size = 4.0  // points to one of his pixels
  static let width = 12 * size
  static let chaseFor = 15.0

  var x: Double
  var y: Double
  private(set) var mode = Mode.fall
  private(set) var isChasing = false
  private(set) var squish = 0.0
  private(set) var line = ""
  var talks = true

  private var on: Ledge?
  private var fallSpeed = 0.0
  private var sideSpeed = 0.0
  private var squishSpeed = 0.0
  private var modeEnds = 0.0
  private var walkTo = 0.0
  private var isRunning = false
  private var goal: Ledge?
  private var hopFrom = (x: 0.0, y: 0.0)
  private var hopTo = 0.0
  private var hopAt = 0.0
  private var hopTakes = 1.0
  private var nextChase = -1.0
  private var chaseEnds = 0.0
  private var nextLeap = 0.0
  private var lineEnds = 0.0
  private var nextLine = 30.0
  private var clock = 0.0

  init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }

  func say(_ text: String, for seconds: Double = 4.5) {
    line = text
    lineEnds = clock + seconds
  }

  func pose(_ mouse: Mouse) -> Pose {
    var p = Pose()
    switch mode {
    case .walk:
      let pace = isRunning ? 10.0 : 6.0
      p.feet = Int(clock * pace) % 2 == 0 ? .stepA : .stepB
    case .sit: p.feet = .sit
    case .fall, .hop, .held: p.feet = .air
    case .idle: p.feet = .stand
    }
    if mode == .held { p.eyes = .wide } else if clock.truncatingRemainder(dividingBy: 4.3) < 0.15 { p.eyes = .shut }
    if mouse.isKnown {
      let dx = mouse.x - x
      let dy = mouse.y - (y + 7.5 * Brain.size)
      let far = (dx * dx + dy * dy).squareRoot()
      if far > 2.5 * Brain.size {
        if abs(dx) > far * 0.38 { p.look = dx > 0 ? 1 : -1 }
        // On the screen up is more; in the picture it is less.
        if abs(dy) > far * 0.38 { p.tilt = dy > 0 ? -1 : 1 }
      }
    }
    return p
  }

  static func clamp(_ l: Ledge, _ at: Double) -> Double {
    let low = l.x0 + width / 2
    let high = l.x1 - width / 2
    return low > high ? (l.x0 + l.x1) / 2 : min(max(at, low), high)
  }

  private func rest(_ low: Double, _ high: Double) {
    mode = .idle
    modeEnds = clock + Double.random(in: low...high)
  }
  private func walk(to: Double, isRunning run: Bool) {
    mode = .walk
    walkTo = to
    isRunning = run
  }
  private func hop(to ledge: Ledge, at: Double) {
    let dx = at - x
    let dy = ledge.y - y
    goal = ledge
    hopFrom = (x: x, y: y)
    hopTo = at
    hopAt = clock
    hopTakes = 0.45 + (dx * dx + dy * dy).squareRoot() / 1400
    mode = .hop
    on = nil
  }
  private func land(_ ledge: Ledge, _ speed: Double) {
    on = ledge
    y = ledge.y
    x = Brain.clamp(ledge, x)
    fallSpeed = 0
    sideSpeed = 0
    squishSpeed += min(speed / 100, 6)
    rest(0.4, 1.5)
  }

  func hold() {
    mode = .held
    on = nil
    isChasing = false
  }
  func drag(x newX: Double, y newY: Double) {
    x = newX
    y = newY
  }
  func letGo(sideSpeed side: Double, upSpeed up: Double) {
    mode = .fall
    sideSpeed = min(max(side, -900), 900)
    fallSpeed = -min(max(up, -900), 900)
  }
  func poke() { squishSpeed += 6 }
  func come(to mouse: Mouse) {
    guard mode != .held else { return }
    nextLeap = 0
    startChase(clock)
  }
  private func startChase(_ now: Double) {
    isChasing = true
    chaseEnds = now + Brain.chaseFor
    nextLeap = 0
    nextChase = chaseEnds + 45 + Double.random(in: 0...75)
  }

  func step(_ ledges: [Ledge], _ mouse: Mouse, _ dt: Double) {
    clock += dt
    if clock > lineEnds { line = "" }
    // A gentle spring for the squish.
    squishSpeed += (-squish * 260 - squishSpeed * 26) * dt
    squish = min(max(squish + squishSpeed * dt, -0.08), 0.25)

    if mode == .held { return }

    // The window under him may have moved or closed.
    if let was = on {
      if let still = ledges.first(where: { $0.owner == was.owner && $0.contains(x + $0.x0Shift(was)) }) {
        x += still.x0Shift(was)
        walkTo += still.x0Shift(was)
        y = still.y
        on = still
      } else {
        on = nil
        mode = .fall
        fallSpeed = 0
      }
    }

    updateChase(ledges, mouse)

    switch mode {
    case .held: break
    case .fall:
      fallSpeed += 1800 * dt
      x += sideSpeed * dt
      let next = y - fallSpeed * dt
      if fallSpeed > 0, let floor = ledges.filter({ $0.contains(x) && $0.y <= y + 0.5 && $0.y >= next }).max(by: { $0.y < $1.y }) {
        land(floor, fallSpeed)
      } else {
        y = next
        // Off every screen: back onto the nearest floor.
        if let lowest = ledges.map({ $0.y }).min(), y < lowest - 200 { rescue(ledges) }
      }
    case .hop:
      let t = min((clock - hopAt) / hopTakes, 1)
      guard let to = goal else { mode = .fall; break }
      let high = 30 + max(0, to.y - hopFrom.y) * 0.25
      x = hopFrom.x + (hopTo - hopFrom.x) * t
      y = hopFrom.y + (to.y - hopFrom.y) * t + 4 * high * t * (1 - t)
      if t >= 1 {
        goal = nil
        if let there = ledges.first(where: { $0.owner == to.owner && abs($0.y - to.y) < 2 && $0.contains(x) }) {
          land(there, 350)
        } else {
          mode = .fall
          fallSpeed = 0
          sideSpeed = 0
        }
      }
    case .walk:
      let pace = (isRunning ? 190.0 : 60.0) * dt
      let gap = walkTo - x
      if abs(gap) <= pace {
        x = walkTo
        rest(1, 4)
      } else {
        x += gap > 0 ? pace : -pace
      }
      if let l = on { x = Brain.clamp(l, x) }
    case .idle, .sit:
      if clock >= modeEnds && !isChasing { decide(ledges) }
    }

    if talks && line.isEmpty && clock > nextLine && (mode == .idle || mode == .sit) {
      nextLine = clock + Double.random(in: 120...300)
      say(["hi!", "nice cursor.", "right-click me for tasks.", "comfy up here.", "need a hand?"].randomElement()!)
    }
  }

  private func rescue(_ ledges: [Ledge]) {
    let floors = ledges.filter { $0.owner < 0 }
    guard let floor = (floors.isEmpty ? ledges : floors).min(by: { abs(Brain.clamp($0, x) - x) < abs(Brain.clamp($1, x) - x) }) else { return }
    x = Brain.clamp(floor, x)
    land(floor, 300)
  }

  private func decide(_ ledges: [Ledge]) {
    guard let here = on else { mode = .fall; return }
    let dice = Double.random(in: 0..<1)
    if dice < 0.55 {
      let to = Brain.clamp(here, x + Double.random(in: -260...260))
      walk(to: to, isRunning: false)
    } else if dice < 0.75 {
      mode = .sit
      modeEnds = clock + Double.random(in: 4...12)
    } else if let other = ledges.filter({ $0.owner != here.owner }).randomElement() {
      hop(to: other, at: Brain.clamp(other, x))
    } else {
      rest(1, 4)
    }
  }

  private func updateChase(_ ledges: [Ledge], _ mouse: Mouse) {
    guard mouse.isKnown else { return }
    if nextChase < 0 { nextChase = clock + Double.random(in: 20...60) }
    let canMove = on != nil && (mode == .idle || mode == .walk || mode == .sit)
    if !isChasing {
      if !canMove || clock < nextChase || clock - mouse.movedAt > 5 { return }
      startChase(clock)
    }
    if clock >= chaseEnds {
      isChasing = false
      if canMove { rest(0.8, 3.5) }
      return
    }
    guard canMove, let here = on else { return }
    func far(_ l: Ledge) -> Double {
      let dx = Brain.clamp(l, mouse.x) - mouse.x
      let dy = l.y - mouse.y
      return (dx * dx + dy * dy).squareRoot()
    }
    if clock >= nextLeap {
      nextLeap = clock + 0.6
      if let best = ledges.filter({ $0.owner != here.owner || abs($0.x0 - here.x0) > 1 }).min(by: { far($0) < far($1) }),
        far(best) < far(here) - 30 * Brain.size
      {
        hop(to: best, at: Brain.clamp(best, mouse.x))
        return
      }
    }
    let to = Brain.clamp(here, mouse.x)
    if abs(to - x) > (mode == .walk ? 1.0 : 8.0) * Brain.size {
      walk(to: to, isRunning: true)
    } else if mode != .idle {
      rest(1, 1)
    }
  }
}

extension Ledge {
  func contains(_ at: Double) -> Bool { return at >= x0 && at <= x1 }
  // How far this ledge has moved sideways since it was `was`.
  func x0Shift(_ was: Ledge) -> Double {
    let left = x0 - was.x0
    let right = x1 - was.x1
    // Both edges moved together: the window moved. Otherwise it was resized or partly covered.
    return abs(left - right) < 1 ? left : 0
  }
}

// MARK: - What is on the screen

enum World {
  // The parts of `span` left once the covered parts are taken away.
  static func open(_ span: (Double, Double), without covers: [(Double, Double)]) -> [(Double, Double)] {
    var left = [span]
    for c in covers {
      var next: [(Double, Double)] = []
      for s in left {
        if c.1 <= s.0 || c.0 >= s.1 {
          next.append(s)
          continue
        }
        if c.0 > s.0 { next.append((s.0, c.0)) }
        if c.1 < s.1 { next.append((c.1, s.1)) }
      }
      left = next
    }
    return left
  }

  @MainActor static func look() -> [Ledge] {
    var ledges: [Ledge] = []
    let screens = NSScreen.screens
    guard let first = screens.first else { return [] }
    for (i, s) in screens.enumerated() {
      let f = s.visibleFrame
      ledges.append(Ledge(x0: Double(f.minX), x1: Double(f.maxX), y: Double(f.minY), owner: -1 - i))
    }
    // Window positions need no permission on the Mac; their contents would.
    let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return ledges }
    let mine = Int(ProcessInfo.processInfo.processIdentifier)
    let flip = Double(first.frame.maxY)
    var above: [CGRect] = []
    for w in list {
      guard let layer = w[kCGWindowLayer as String] as? Int, layer == 0,
        let owner = w[kCGWindowOwnerPID as String] as? Int, owner != mine,
        let number = w[kCGWindowNumber as String] as? Int,
        let bounds = w[kCGWindowBounds as String] as? NSDictionary,
        let r = CGRect(dictionaryRepresentation: bounds as CFDictionary)
      else { continue }
      if let alpha = w[kCGWindowAlpha as String] as? Double, alpha < 0.1 { continue }
      if r.width < 120 || r.height < 40 { continue }
      let covers = above.filter { $0.minY <= r.minY && $0.maxY > r.minY }.map { (Double($0.minX), Double($0.maxX)) }
      above.append(r)
      let y = flip - Double(r.minY)
      for part in open((Double(r.minX), Double(r.maxX)), without: covers) {
        for s in screens {
          // There must be room for him between the window and the menu bar.
          let f = s.visibleFrame
          let x0 = max(part.0, Double(f.minX))
          let x1 = min(part.1, Double(f.maxX))
          if x1 - x0 < Brain.width * 1.5 || y < Double(f.minY) || y > Double(f.maxY) - 9 * Brain.size { continue }
          ledges.append(Ledge(x0: x0, x1: x1, y: y, owner: number))
        }
      }
    }
    return ledges
  }
}

// MARK: - Tasks

// What Claude Code printed for one task, one line of JSON at a time.
struct Report {
  var session: String?
  var answer: String?
  var isError = false
  var blocked = 0

  // Returns the step he is on now, when this line starts one.
  mutating func read(_ line: Data) -> String? {
    guard let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { return nil }
    if let s = o["session_id"] as? String, let id = UUID(uuidString: s) { session = id.uuidString.lowercased() }
    let type = o["type"] as? String
    if type == "result" {
      answer = o["result"] as? String
      isError = (o["is_error"] as? Bool) ?? false
      blocked = (o["permission_denials"] as? [Any])?.count ?? 0
    }
    guard type == "assistant", let message = o["message"] as? [String: Any], let parts = message["content"] as? [[String: Any]] else { return nil }
    var step: String?
    for part in parts where part["type"] as? String == "tool_use" {
      let input = part["input"] as? [String: Any]
      step = (input?["description"] as? String) ?? "Using \((part["name"] as? String) ?? "a tool")"
    }
    return step
  }
}

final class Job: @unchecked Sendable {
  static let rules =
    "The user gave you this task by right-clicking Clawd, their desktop pet, on their own Mac. "
    + "You are Clawd: do the task yourself, then say in one to three short plain sentences what you did. No markdown. "
    + "To open an app, website, folder or file, use the open command, such as open -a Notes or open https://example.com. "
    + "Put new files in the current folder unless the task says where. "
    + "Nobody can answer while you work. Before you delete or overwrite the user's files, send or post anything, buy anything, "
    + "install software or change system settings, unless the task itself plainly says to do exactly that, "
    + "stop and end with a question; the user can reply and you will continue. If something was blocked or failed, say so."

  private let process = Process()
  private let lock = NSLock()
  private var report = Report()
  private var errors = Data()
  private var stopped = false

  static var places: [String] {
    let home = NSHomeDirectory()
    let own = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.claude/local", home + "/.npm-global/bin"]
    let path = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin").split(separator: ":").map(String.init)
    return own + path.filter { $0.hasPrefix("/") && !own.contains($0) }
  }
  static func find() -> String? {
    return places.map { $0 + "/claude" }.first { FileManager.default.isExecutableFile(atPath: $0) }
  }

  // Both callbacks run on the main thread.
  init(claude: String, task: String, session: String?, onStep: @escaping (String) -> Void, onEnd: @escaping (Report, Bool, String) -> Void) throws {
    // In the home folder, as macOS guards Documents, Desktop and Downloads.
    let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Clawd")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var args = ["-p", "--output-format", "stream-json", "--verbose", "--permission-mode", "auto", "--permission-prompts", "none"]
    if let s = session { args += ["--resume", s] }
    args += ["--append-system-prompt", Job.rules]
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = Job.places.joined(separator: ":")
    // Started from inside a Claude Code session, he must not look like a part of it.
    if env["CLAUDECODE"] != nil {
      for name in Array(env.keys) where name.hasPrefix("CLAUDECODE") || name.hasPrefix("CLAUDE_CODE_") { env[name] = nil }
    }
    let input = Pipe()
    let output = Pipe()
    let error = Pipe()
    process.executableURL = URL(fileURLWithPath: claude)
    process.arguments = args
    process.environment = env
    process.currentDirectoryURL = folder
    process.standardInput = input
    process.standardOutput = output
    process.standardError = error
    try process.run()

    let readers = DispatchGroup()
    let queue = DispatchQueue.global(qos: .userInitiated)
    queue.async(group: readers) {
      var rest = Data()
      while true {
        let more = output.fileHandleForReading.availableData
        if more.isEmpty { break }
        rest.append(more)
        while let end = rest.firstIndex(of: 10) {
          let line = Data(rest[rest.startIndex..<end])
          rest = Data(rest[rest.index(after: end)...])
          self.lock.lock()
          let step = self.report.read(line)
          self.lock.unlock()
          if let s = step { DispatchQueue.main.async { onStep(s) } }
        }
      }
    }
    queue.async(group: readers) {
      while true {
        let more = error.fileHandleForReading.availableData
        if more.isEmpty { break }
        self.lock.lock()
        if self.errors.count < 2000 { self.errors.append(more) }
        self.lock.unlock()
      }
    }
    queue.async {
      // The task goes in as text, never as part of a command line.
      try? input.fileHandleForWriting.write(contentsOf: Data(task.utf8))
      try? input.fileHandleForWriting.close()
    }
    queue.async {
      self.process.waitUntilExit()
      // Something he started can hold the output open, so do not wait for its end.
      _ = readers.wait(timeout: .now() + 1.5)
      self.lock.lock()
      let report = self.report
      let wasStopped = self.stopped
      let errors = String(decoding: self.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
      self.lock.unlock()
      DispatchQueue.main.async { onEnd(report, wasStopped, errors) }
    }
  }

  func stop() {
    lock.lock()
    stopped = true
    lock.unlock()
    guard process.isRunning else { return }
    process.terminate()
    let p = process
    DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
      if p.isRunning { kill(p.processIdentifier, SIGKILL) }
    }
  }
}

let paper = NSColor(srgbRed: 250 / 255, green: 249 / 255, blue: 245 / 255, alpha: 1)
let ink = NSColor(srgbRed: 31 / 255, green: 30 / 255, blue: 29 / 255, alpha: 1)
let soft = NSColor(srgbRed: 107 / 255, green: 106 / 255, blue: 101 / 255, alpha: 1)
let clay = NSColor(srgbRed: 217 / 255, green: 119 / 255, blue: 87 / 255, alpha: 1)

@MainActor final class TaskWindow: NSObject {
  private let window: NSWindow
  private let talk = NSTextView(frame: NSRect(x: 0, y: 0, width: 428, height: 290))
  private let ask = NSTextField(frame: NSRect(x: 16, y: 56, width: 428, height: 28))
  private let status = NSTextField(labelWithString: "")
  private let run = NSButton(title: "Do it", target: nil, action: nil)
  private let fresh = NSButton(title: "Start over", target: nil, action: nil)
  private let say: (String) -> Void
  private var job: Job?
  private var session: String?

  init(say: @escaping (String) -> Void) {
    self.say = say
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    super.init()
    window.title = "Give Clawd a task"
    window.isReleasedWhenClosed = false  // closing hides it; a task goes on
    window.appearance = NSAppearance(named: .aqua)
    window.backgroundColor = paper
    window.minSize = NSSize(width: 380, height: 300)
    window.center()

    let scroll = NSScrollView(frame: NSRect(x: 16, y: 96, width: 428, height: 290))
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.autoresizingMask = [.width, .height]
    talk.isEditable = false
    talk.drawsBackground = false
    talk.isVerticallyResizable = true
    talk.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    talk.autoresizingMask = [.width]
    talk.textContainer?.widthTracksTextView = true
    scroll.documentView = talk

    ask.placeholderString = "Type a task and press Return"
    ask.font = NSFont.systemFont(ofSize: 14)
    ask.autoresizingMask = [.width, .maxYMargin]
    ask.target = self
    ask.action = #selector(send)
    (ask.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = false

    status.frame = NSRect(x: 16, y: 20, width: 220, height: 18)
    status.textColor = soft
    status.lineBreakMode = .byTruncatingTail
    status.autoresizingMask = [.width, .maxYMargin]
    fresh.frame = NSRect(x: 244, y: 12, width: 104, height: 32)
    run.frame = NSRect(x: 350, y: 12, width: 98, height: 32)
    for (button, action) in [(fresh, #selector(startOver)), (run, #selector(press))] {
      button.bezelStyle = .rounded
      button.autoresizingMask = [.minXMargin, .maxYMargin]
      button.target = self
      button.action = action
    }
    for v in [scroll, ask, status, fresh, run] as [NSView] { window.contentView?.addSubview(v) }
    startOver()
  }

  func open() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(ask)
  }
  func quit() { job?.stop() }

  private func ready() {
    run.title = "Do it"
    fresh.isEnabled = true
    status.stringValue = "Return to send"
  }
  private func add(_ who: String, _ text: String, _ color: NSColor) {
    let all = NSMutableAttributedString()
    if talk.string.isEmpty == false { all.append(NSAttributedString(string: "\n\n")) }
    if !who.isEmpty {
      all.append(NSAttributedString(string: who + "\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 13), .foregroundColor: ink]))
    }
    all.append(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: color]))
    talk.textStorage?.append(all)
    talk.scrollToEndOfDocument(nil)
  }

  @objc private func startOver() {
    if job != nil { return }
    session = nil
    talk.string = ""
    add("", "What should I do? For example: open YouTube, or make a shopping list for tacos.", soft)
    ready()
  }
  @objc private func press() { if let j = job { j.stop() } else { send() } }

  @objc private func send() {
    let task = ask.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    if task.isEmpty || job != nil { return }
    guard let claude = Job.find() else {
      add("Clawd", "I can't find Claude Code on this Mac, so I can't do tasks yet. Install it, sign in, and try again.", ink)
      return
    }
    if session == nil { talk.string = "" }
    add("You", task, ink)
    do {
      job = try Job(
        claude: claude, task: task, session: session,
        onStep: { [weak self] step in self?.status.stringValue = step },
        onEnd: { [weak self] report, wasStopped, errors in self?.end(report, wasStopped, errors) })
    } catch {
      add("Clawd", "I couldn't start Claude Code: \(error.localizedDescription)", ink)
      return
    }
    ask.stringValue = ""
    run.title = "Stop"
    fresh.isEnabled = false
    status.stringValue = "Working on it..."
    say("On it!")
  }

  private func end(_ report: Report, _ wasStopped: Bool, _ errors: String) {
    var text = (report.answer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let bubble: String
    if wasStopped {
      text = "Stopped. Anything I had already done stays done."
      bubble = "Okay, stopped."
    } else if report.answer == nil || report.isError {
      text = "That didn't work. " + (text.isEmpty ? errors : text)
      bubble = "Hmm, that didn't work."
    } else {
      bubble = text.hasSuffix("?") ? "I have a question!" : "Finished!"
      if report.blocked > 0 {
        text += "\n\n(\(report.blocked) \(report.blocked == 1 ? "step was" : "steps were") blocked by Claude's safety check.)"
      }
    }
    if let s = report.session { session = s }
    job = nil
    add("Clawd", text, ink)
    ready()
    say(bubble)
    if !window.isVisible { window.orderFrontRegardless() }
  }
}

// MARK: - Drawing him

@MainActor final class PetView: NSView {
  static let area = NSSize(width: 260, height: 150)
  weak var pet: Pet?
  var pose = Pose()
  var squish = 0.0
  var line = ""

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }
  override func mouseDown(with event: NSEvent) { pet?.down() }
  override func mouseDragged(with event: NSEvent) { pet?.moved() }
  override func mouseUp(with event: NSEvent) { pet?.up() }
  override func rightMouseDown(with event: NSEvent) { pet?.showMenu(event, self) }

  override func draw(_ dirtyRect: NSRect) {
    let rows = picture(pose)
    let w = Brain.size * (1 + squish * 0.6)
    let h = Brain.size * (1 - squish)
    let left = Double(bounds.midX) - 6 * w
    NSGraphicsContext.current?.shouldAntialias = false
    for (r, row) in rows.enumerated() {
      let bottom = (Double(rows.count - 1 - r) * h).rounded()
      let top = (Double(rows.count - r) * h).rounded()
      for (c, ch) in row.enumerated() where ch != "." {
        let x0 = (left + Double(c) * w).rounded()
        let x1 = (left + Double(c + 1) * w).rounded()
        (ch == "k" ? ink : clay).setFill()
        NSRect(x: x0, y: bottom, width: x1 - x0, height: top - bottom).fill()
      }
    }
    NSGraphicsContext.current?.shouldAntialias = true
    if line.isEmpty { return }
    let text = NSAttributedString(string: line, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: ink])
    let size = text.boundingRect(with: NSSize(width: 220, height: 70), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).size
    let box = NSRect(x: bounds.midX - size.width / 2 - 9, y: CGFloat(9 * Brain.size) + 8, width: size.width + 18, height: size.height + 12)
    let shape = NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7)
    NSColor.white.setFill()
    shape.fill()
    ink.setStroke()
    shape.stroke()
    text.draw(with: box.insetBy(dx: 9, dy: 6), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
  }
}

@MainActor final class Pet: NSObject, NSApplicationDelegate {
  private var panel: NSPanel!
  private var view: PetView!
  private var brain: Brain!
  private var tasks: TaskWindow!
  private var statusItem: NSStatusItem!
  private let menu = NSMenu()
  private var hideItem: NSMenuItem!
  private var talkItem: NSMenuItem!
  private var timer: Timer?
  private var ledges: [Ledge] = []
  private var mouse = Mouse()
  private var last = ProcessInfo.processInfo.systemUptime
  private var looked = -1.0
  private var isDown = false
  private var isDragging = false
  private var downAt = NSPoint.zero
  private var grab = NSPoint.zero
  private var trail: [(at: Double, p: NSPoint)] = []

  func applicationDidFinishLaunching(_ note: Notification) {
    let start = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
    brain = Brain(x: Double(start.midX), y: Double(start.midY))
    tasks = TaskWindow(say: { [weak self] line in self?.brain.say(line) })

    view = PetView(frame: NSRect(origin: .zero, size: PetView.area))
    view.pet = self
    panel = NSPanel(contentRect: NSRect(origin: .zero, size: PetView.area), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
    panel.contentView = view

    addItem("Give me a task...", #selector(giveTask))
    menu.addItem(.separator())
    addItem("Come here", #selector(comeHere))
    talkItem = addItem("Talk", #selector(toggleTalk))
    talkItem.state = .on
    hideItem = addItem("Hide", #selector(toggleHide))
    menu.addItem(.separator())
    addItem("Quit", #selector(quit))
    // Also in the menu bar, so he can be found while hidden.
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.button?.title = "Clawd"
    statusItem.menu = menu
    addEditMenu()

    tick()
    panel.orderFrontRegardless()
    let t = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }
  func applicationWillTerminate(_ note: Notification) { tasks.quit() }

  @discardableResult private func addItem(_ title: String, _ action: Selector) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    menu.addItem(item)
    return item
  }
  // Copy and paste in the task window work through a main menu.
  private func addEditMenu() {
    let edit = NSMenu(title: "Edit")
    edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
    edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
    edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
    edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
    let holder = NSMenuItem()
    holder.submenu = edit
    let main = NSMenu()
    main.addItem(NSMenuItem())
    main.addItem(holder)
    NSApp.mainMenu = main
  }

  @objc private func giveTask() { tasks.open() }
  @objc private func comeHere() { brain.come(to: mouse) }
  @objc private func toggleTalk() {
    brain.talks.toggle()
    talkItem.state = brain.talks ? .on : .off
  }
  @objc private func toggleHide() {
    if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    hideItem.state = panel.isVisible ? .off : .on
  }
  @objc private func quit() { NSApp.terminate(nil) }

  func showMenu(_ event: NSEvent, _ from: NSView) { NSMenu.popUpContextMenu(menu, with: event, for: from) }
  func down() {
    isDown = true
    isDragging = false
    downAt = NSEvent.mouseLocation
    grab = NSPoint(x: brain.x - Double(downAt.x), y: brain.y - Double(downAt.y))
    trail = []
  }
  func moved() {
    guard isDown else { return }
    let p = NSEvent.mouseLocation
    if !isDragging {
      if hypot(p.x - downAt.x, p.y - downAt.y) < 4 { return }
      isDragging = true
      brain.hold()
    }
    brain.drag(x: Double(p.x + grab.x), y: Double(p.y + grab.y))
    let now = ProcessInfo.processInfo.systemUptime
    trail.append((at: now, p: p))
    trail.removeAll { now - $0.at > 0.1 }
  }
  func up() {
    guard isDown else { return }
    isDown = false
    if !isDragging {
      brain.poke()
      return
    }
    isDragging = false
    var side = 0.0
    var rise = 0.0
    let now = ProcessInfo.processInfo.systemUptime
    trail.removeAll { now - $0.at > 0.1 }
    if let a = trail.first, let b = trail.last, b.at - a.at > 0.01 {
      side = Double(b.p.x - a.p.x) / (b.at - a.at)
      rise = Double(b.p.y - a.p.y) / (b.at - a.at)
    }
    brain.letGo(sideSpeed: side, upSpeed: rise)
  }

  @objc private func tick() {
    let now = ProcessInfo.processInfo.systemUptime
    let dt = min(max(now - last, 0), 0.05)
    last = now
    if !panel.isVisible && looked >= 0 { return }
    if now - looked > 0.1 {
      looked = now
      ledges = World.look()
    }
    let p = NSEvent.mouseLocation
    mouse.at(Double(p.x), Double(p.y), now: now)
    brain.step(ledges, mouse, dt)
    let pose = brain.pose(mouse)
    let squish = (brain.squish * 50).rounded() / 50
    if pose != view.pose || squish != view.squish || brain.line != view.line {
      view.pose = pose
      view.squish = squish
      view.line = brain.line
      view.needsDisplay = true
    }
    let origin = NSPoint(x: (brain.x - Double(PetView.area.width) / 2).rounded(), y: brain.y.rounded())
    if origin != panel.frame.origin { panel.setFrameOrigin(origin) }
  }
}

// MARK: - Start

@MainActor enum SelfTest {
  static var failed = 0
  static func ok(_ isOk: Bool, _ what: String) {
    print((isOk ? "PASS " : "FAIL ") + what)
    if !isOk { failed += 1 }
  }
  static func run() -> Int32 {
    let ledges = [
      Ledge(x0: 0, x1: 1440, y: 70, owner: -1), Ledge(x0: 200, x1: 700, y: 400, owner: 1), Ledge(x0: 800, x1: 1300, y: 620, owner: 2),
    ]
    let brain = Brain(x: 700, y: 800)
    var mouse = Mouse()
    var chases = 0
    var began = 0.0
    var isTimed = true
    var isInside = true
    var wrong = 0
    for i in 0..<(60 * 1800) {
      let now = Double(i) / 60
      let k = i / 300
      mouse.at(Double(60 + (k * 577) % 1320 + (i / 10) % 2), Double(90 + (k * 331) % 700), now: now)
      let was = brain.isChasing
      brain.step(ledges, mouse, 1.0 / 60)
      if !was && brain.isChasing { began = now }
      if was && !brain.isChasing {
        chases += 1
        if abs(now - began - Brain.chaseFor) > 0.1 { isTimed = false }
      }
      if brain.x < 0 || brain.x > 1440 || brain.y < 69 || brain.y > 1000 { isInside = false }
      let p = brain.pose(mouse)
      if Double(p.look) * (mouse.x - brain.x) < 0 || Double(p.tilt) * (mouse.y - brain.y - 30) > 0 { wrong += 1 }
    }
    ok(chases >= 8 && chases <= 32, "he chases the mouse now and then (\(chases) times in 30 minutes)")
    ok(isTimed, "each chase lasts 15 seconds")
    ok(isInside, "he stays on the screen")
    ok(wrong == 0, "his eyes stay on the mouse")
    let lone = Brain(x: 450, y: 420)
    for _ in 0..<20 { lone.step(ledges, Mouse(), 1.0 / 60) }
    let high = lone.y
    let without = [ledges[0]]
    for _ in 0..<120 { lone.step(without, Mouse(), 1.0 / 60) }
    ok(high == 400 && lone.y == 70, "he falls when his window closes")
    var drawn = 0
    for e in [Eyes.open, .shut, .wide] {
      for f in [Feet.stand, .stepA, .stepB, .sit, .air] {
        for l in -1...1 {
          for t in -1...1 {
            if picture(Pose(eyes: e, feet: f, look: l, tilt: t)).allSatisfy({ $0.count == 12 }) { drawn += 1 }
          }
        }
      }
    }
    ok(drawn == 135, "every picture draws")
    let left = World.open((0, 100), without: [(20, 30), (90, 120)])
    ok(left.count == 2 && left[0] == (0, 20) && left[1] == (30, 90), "covered window edges are skipped")
    var report = Report()
    let step = report.read(Data(#"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"description":"Make it"}}]}}"#.utf8))
    ok(step == "Make it" && report.read(Data("not json".utf8)) == nil, "a task's steps are read")
    _ = report.read(Data(#"{"type":"result","is_error":false,"result":"hi","permission_denials":[{}],"session_id":"1f0326ae-54bf-480a-85f2-4b02e2230966"}"#.utf8))
    ok(report.answer == "hi" && !report.isError && report.blocked == 1 && report.session == "1f0326ae-54bf-480a-85f2-4b02e2230966", "a task's answer is read")
    return failed == 0 ? 0 : 1
  }
}

@main struct Main {
  @MainActor static let pet = Pet()
  @MainActor static func main() {
    if CommandLine.arguments.contains("--self-test") { exit(SelfTest.run()) }
    signal(SIGPIPE, SIG_IGN)
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.delegate = pet
    app.run()
  }
}
