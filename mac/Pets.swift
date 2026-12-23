// The pets on the screen: their windows, their fights and their menu.
import AppKit

func hex(_ v: Int) -> NSColor {
  return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}

// Where the top of a menu goes: below the mouse if it fits there, else above it,
// and never past the top of the screen.
func menuTop(_ mouse: Double, _ height: Double, _ low: Double, _ high: Double) -> Double {
  return min(mouse - height >= low ? mouse : max(mouse + height, low + height), high)
}

struct Friend {
  static let names = ["Bob", "Pip", "Mochi", "Turbo", "Bean", "Waffle", "Gizmo", "Noodle", "Kevin", "Pickle"]
  static let colors = [("Blue", 0x5b8def), ("Green", 0x57b36a), ("Purple", 0x9b6fe0), ("Pink", 0xec7fb0), ("Yellow", 0xe8b53a), ("Teal", 0x3db5b0), ("Grey", 0x8d939c), ("Orange", 0xd97757)]
  static let clawd = 7
  static let most = 8
  static let longestName = 12
  var name: String
  var color: Int

  static func load() -> [Friend] {
    let saved = UserDefaults.standard.array(forKey: "friends") as? [[String: Any]] ?? []
    return saved.prefix(most - 1).compactMap { one in
      guard let name = one["name"] as? String, let color = one["color"] as? Int, colors.indices.contains(color) else { return nil }
      return Friend(name: String(name.prefix(longestName)), color: color)
    }
  }
  static func save(_ all: [Friend]) {
    UserDefaults.standard.set(all.map { ["name": $0.name, "color": $0.color] as [String: Any] }, forKey: "friends")
  }
}

@MainActor final class PetView: NSView {
  static let area = NSSize(width: 260, height: 150)
  weak var pal: Pal?
  var pose = Pose()
  var squish = 0.0
  var line = ""
  var coat = clay

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }
  override func mouseDown(with event: NSEvent) { pal?.down() }
  override func mouseDragged(with event: NSEvent) { pal?.moved() }
  override func mouseUp(with event: NSEvent) { pal?.up() }
  override func rightMouseDown(with event: NSEvent) {
    guard let p = pal else { return }
    p.app?.showMenu(for: p)
  }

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
        (ch == "k" ? ink : coat).setFill()
        NSRect(x: x0, y: bottom, width: x1 - x0, height: top - bottom).fill()
      }
    }
    NSGraphicsContext.current?.shouldAntialias = true
    if line.isEmpty { return }
    let text = NSAttributedString(string: line, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: ink])
    let size = text.boundingRect(with: NSSize(width: 220, height: 70), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).size
    // In a fight the bubble goes above his health bars.
    let gap: CGFloat = pal?.brain.mode == .fight ? 30 : 8
    let box = NSRect(x: bounds.midX - size.width / 2 - 9, y: CGFloat(9 * Brain.size) + gap, width: size.width + 18, height: size.height + 12)
    let shape = NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7)
    NSColor.white.setFill()
    shape.fill()
    ink.setStroke()
    shape.stroke()
    text.draw(with: box.insetBy(dx: 9, dy: 6), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
  }
}

@MainActor func overlay(_ size: NSSize, _ view: NSView) -> NSPanel {
  let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  panel.isOpaque = false
  panel.backgroundColor = .clear
  panel.hasShadow = false
  panel.level = .floating
  panel.hidesOnDeactivate = false
  panel.isReleasedWhenClosed = false
  panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
  panel.contentView = view
  return panel
}

// One pet: how he behaves, his window, and being picked up.
@MainActor final class Pal: NSObject {
  let brain: Brain
  let view: PetView
  let panel: NSPanel
  weak var app: Pet?
  var friend: Friend { didSet { dress() } }
  private var isDown = false
  private var isDragging = false
  private var downAt = NSPoint.zero
  private var grab = NSPoint.zero
  private var trail: [(at: Double, p: NSPoint)] = []

  init(_ friend: Friend, x: Double, y: Double, app: Pet) {
    self.friend = friend
    self.app = app
    brain = Brain(x: x, y: y)
    view = PetView(frame: NSRect(origin: .zero, size: PetView.area))
    panel = overlay(PetView.area, view)
    super.init()
    view.pal = self
    dress()
  }
  private func dress() {
    brain.name = friend.name
    view.coat = hex(Friend.colors[friend.color].1)
    view.needsDisplay = true
  }

  func show(_ mouse: Mouse) {
    let pose = brain.pose(mouse)
    let squish = (brain.squish * 50).rounded() / 50
    if pose != view.pose || squish != view.squish || brain.line != view.line {
      view.pose = pose
      view.squish = squish
      view.line = brain.line
      view.needsDisplay = true
    }
    let alpha = CGFloat(brain.alpha)
    if abs(panel.alphaValue - alpha) > 0.001 { panel.alphaValue = alpha }
    let origin = NSPoint(x: (brain.x - Double(PetView.area.width) / 2).rounded(), y: brain.y.rounded())
    if origin != panel.frame.origin { panel.setFrameOrigin(origin) }
  }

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
      app?.pickedUp(self)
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
}

// MARK: - What a fight looks like

@MainActor final class StageView: NSView {
  static let area = NSSize(width: 520, height: 270)
  static let rifle = ["....kk........", "tt.tttttkkkk..", "tttddttttttkkk", "t..k.kk.......", "...k.kk......."]
  static let pump = ["ww.kkkkkkkkkkk", "wwwkkkgwwwwg..", ".w.k.........."]
  static let paints: [Character: NSColor] = ["k": hex(0x2b2d31), "t": hex(0xc9a56a), "d": hex(0x8f6f3f), "w": hex(0x8a5a34), "g": hex(0x9aa0a8)]
  static let wood = hex(0xc08a4e)
  static let plank = hex(0x8a5a34)
  var duel: Duel?

  // From the fight's places to this window's.
  private func at(_ x: Double, _ d: Duel) -> Double { return x - d.middle + Double(StageView.area.width) / 2 }

  override func draw(_ dirtyRect: NSRect) {
    guard let d = duel, d.phase != .gather, d.phase != .over else { return }
    for f in d.fighters where !f.isOut {
      drawCrates(f, d)
      if f.wall > 0 { drawWall(f, d) }
    }
    if d.phase == .end, let l = d.loser, d.phaseFor < Duel.goneAfter { drawBeam(l, d) }
    for f in d.fighters where !f.isOut {
      if d.phase != .end { drawGun(f, d) }
      drawBars(f, d)
    }
    for t in d.tracers {
      let path = NSBezierPath()
      path.move(to: NSPoint(x: at(t.x0, d), y: t.y0))
      path.line(to: NSPoint(x: at(t.x1, d), y: t.y1))
      path.lineWidth = t.isPump ? 4 : 2
      hex(0xffe08a).withAlphaComponent(CGFloat(max(0, 1 - (d.clock - t.at) / 0.12))).setStroke()
      path.stroke()
    }
    for p in d.pops {
      let age = d.clock - p.at
      let color: NSColor
      switch p.kind {
      case .shield: color = hex(0x6fc3ff)
      case .health: color = .white
      case .big: color = hex(0xffd23f)
      case .heal: color = hex(0x7be07b)
      }
      let text = NSAttributedString(
        string: p.text,
        attributes: [
          .font: NSFont.boldSystemFont(ofSize: p.kind == .big ? 18 : 14), .foregroundColor: color.withAlphaComponent(CGFloat(max(0, 1 - age / 0.9))),
          .strokeColor: ink.withAlphaComponent(CGFloat(max(0, 1 - age / 0.9))), .strokeWidth: -4,
        ])
      text.draw(at: NSPoint(x: at(p.x, d) - Double(text.size().width) / 2, y: p.y + age * 30))
    }
  }

  private func drawCrates(_ f: Fighter, _ d: Duel) {
    if f.height < 1 { return }
    let x = at(f.x, d) - 28
    var y = 0.0
    while y < f.height {
      let high = min(Duel.step, f.height - y)
      let box = NSRect(x: x, y: y, width: 56, height: high)
      StageView.wood.setFill()
      box.fill()
      StageView.plank.setFill()
      NSRect(x: x, y: y, width: 56, height: min(2, high)).fill()
      NSRect(x: x, y: y, width: 3, height: high).fill()
      NSRect(x: x + 53, y: y, width: 3, height: high).fill()
      if high > 14 { NSRect(x: x, y: y + 11, width: 56, height: 2).fill() }
      y += Duel.step
    }
  }
  private func drawWall(_ f: Fighter, _ d: Duel) {
    let x = at(d.wallX(f), d) - 4
    let much = CGFloat(0.45 + 0.55 * max(0, f.wall / Duel.wallHealth))
    StageView.wood.withAlphaComponent(much).setFill()
    NSRect(x: x, y: f.height, width: 8, height: Duel.wallHigh).fill()
    StageView.plank.withAlphaComponent(much).setFill()
    for i in 0..<4 { NSRect(x: x, y: f.height + Double(i) * 13, width: 8, height: 2).fill() }
  }
  private func drawGun(_ f: Fighter, _ d: Duel) {
    let art = f.hasPump ? StageView.pump : StageView.rifle
    let size = 2.0
    let kick = d.clock - f.firedAt < 0.08 ? 3.0 : 0
    let start = at(f.x, d) + f.facing * (10 - kick)
    NSGraphicsContext.current?.shouldAntialias = false
    for (r, line) in art.enumerated() {
      for (c, ch) in line.enumerated() {
        guard let paint = StageView.paints[ch] else { continue }
        paint.setFill()
        let x = f.facing > 0 ? start + Double(c) * size : start - Double(c + 1) * size
        NSRect(x: x, y: f.lift + 18 - Double(r) * size, width: size, height: size).fill()
      }
    }
    NSGraphicsContext.current?.shouldAntialias = true
    if d.clock - f.firedAt < 0.06 {
      hex(0xffe08a).setFill()
      let r = f.hasPump ? 8.0 : 5.0
      NSBezierPath(ovalIn: NSRect(x: start + f.facing * 32 - r, y: f.lift + 15 - r, width: 2 * r, height: 2 * r)).fill()
    }
  }
  private func drawBars(_ f: Fighter, _ d: Duel) {
    let x = at(f.x, d) - 25
    let y = f.lift + 42
    for (i, part) in [(f.health, hex(0x57c46a)), (f.shield, hex(0x4aa3ff))].enumerated() {
      let bottom = y + Double(i) * 7
      ink.withAlphaComponent(0.75).setFill()
      NSRect(x: x - 1, y: bottom - 1, width: 52, height: 6).fill()
      part.1.setFill()
      NSRect(x: x, y: bottom, width: part.0 / 2, height: 4).fill()
    }
  }
  private func drawBeam(_ f: Fighter, _ d: Duel) {
    let t = d.phaseFor / Duel.goneAfter
    let x = at(f.x, d)
    let path = NSBezierPath()
    path.move(to: NSPoint(x: x - 12, y: 190))
    path.line(to: NSPoint(x: x + 12, y: 190))
    path.line(to: NSPoint(x: x + 38, y: 0))
    path.line(to: NSPoint(x: x - 38, y: 0))
    path.close()
    hex(0x7fd4ff).withAlphaComponent(CGFloat(0.45 * sin(.pi * min(1, t)))).setFill()
    path.fill()
    hex(0x8d939c).setFill()
    NSBezierPath(roundedRect: NSRect(x: x - 16, y: 190, width: 32, height: 8), xRadius: 4, yRadius: 4).fill()
    hex(0x4aa3ff).setFill()
    NSRect(x: x - 5, y: 187, width: 10, height: 4).fill()
  }
}

// MARK: - All of them together

@MainActor final class Pet: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private var pals: [Pal] = []
  private var tasks: TaskWindow!
  private var statusItem: NSStatusItem!
  private let barMenu = NSMenu()
  private let petMenu = NSMenu()
  private let stageView = StageView(frame: NSRect(origin: .zero, size: StageView.area))
  private var stage: NSPanel!
  private var duel: Duel?
  private var isHidden = false
  private var isTalking = true
  private var isFollowing = true
  private var fightsAtRandom = false
  // For the screenshot check: a friend who is not saved, and fights in a row.
  private let isDemo = CommandLine.arguments.contains("--demo")
  private var nextFight = 0.0
  private var timer: Timer?
  private var ledges: [Ledge] = []
  private var mouse = Mouse()
  private var last = ProcessInfo.processInfo.systemUptime
  private var looked = -1.0

  func applicationDidFinishLaunching(_ note: Notification) {
    stage = overlay(StageView.area, stageView)
    stage.ignoresMouseEvents = true
    let saved = UserDefaults.standard
    isTalking = saved.object(forKey: "talks") as? Bool ?? true
    isFollowing = saved.object(forKey: "follows") as? Bool ?? true
    fightsAtRandom = saved.bool(forKey: "fights")
    tasks = TaskWindow(say: { [weak self] line in self?.pals.first?.brain.say(line) })
    add(Friend(name: "Clawd", color: Friend.clawd))
    for f in isDemo ? [Friend(name: "Bob", color: 0)] : Friend.load() { add(f) }

    // Also in the menu bar, so he can be found while hidden.
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.button?.title = "Clawd"
    barMenu.delegate = self
    statusItem.menu = barMenu
    addEditMenu()

    nextFight = last + (isDemo ? 3 : Double.random(in: 180...480))
    tick()
    let t = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }
  func applicationWillTerminate(_ note: Notification) { tasks.quit() }

  // MARK: Friends

  @discardableResult private func add(_ friend: Friend) -> Pal {
    let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
    let near = pals.first?.brain.x ?? Double(screen.midX)
    let x = min(max(near + (pals.isEmpty ? 0 : Double.random(in: -160...160)), Double(screen.minX) + 40), Double(screen.maxX) - 40)
    let pal = Pal(friend, x: x, y: Double(screen.midY), app: self)
    pal.brain.talks = isTalking
    pal.brain.follows = isFollowing
    pals.append(pal)
    spread()
    pal.show(mouse)
    if !isHidden { pal.panel.orderFrontRegardless() }
    return pal
  }
  // Each aims for his own place beside the mouse: 0, 1, -1, 2, -2...
  private func spread() {
    for (i, p) in pals.enumerated() { p.brain.aside = Double((i + 1) / 2) * (i % 2 == 0 ? -1 : 1) * Brain.width * 1.2 }
  }
  private func save() { if !isDemo { Friend.save(pals.dropFirst().map { $0.friend }) } }
  private func newFriend() -> Pal? {
    if pals.count >= Friend.most { return nil }
    let names = pals.map { $0.friend.name }
    let colors = pals.map { $0.friend.color }
    let pal = add(
      Friend(
        name: Friend.names.filter { !names.contains($0) }.randomElement() ?? "Buddy",
        color: Friend.colors.indices.filter { !colors.contains($0) }.randomElement() ?? 0))
    save()
    pal.brain.say("hi, I'm \(pal.friend.name)!")
    return pal
  }

  // MARK: The menu

  func menuNeedsUpdate(_ menu: NSMenu) {
    if menu === barMenu, let first = pals.first { fill(menu, for: first) }
  }
  func showMenu(for pal: Pal) {
    fill(petMenu, for: pal)
    // Placed by hand: left to macOS, it opened off the top of the screen.
    let p = NSEvent.mouseLocation
    let screen = (NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main)?.visibleFrame ?? .zero
    let size = petMenu.size
    let x = max(Double(screen.minX), min(Double(p.x), Double(screen.maxX - size.width)))
    let top = menuTop(Double(p.y), Double(size.height), Double(screen.minY), Double(screen.maxY))
    petMenu.popUp(positioning: nil, at: NSPoint(x: x, y: top), in: nil)
  }
  @discardableResult private func item(_ menu: NSMenu, _ title: String, _ action: Selector?, _ about: Any? = nil, isOn: Bool = false) -> NSMenuItem {
    let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
    i.target = self
    i.representedObject = about
    i.state = isOn ? .on : .off
    menu.addItem(i)
    return i
  }
  private func fill(_ menu: NSMenu, for pal: Pal) {
    menu.removeAllItems()
    menu.autoenablesItems = false
    item(menu, "Give me a task...", #selector(giveTask))
    menu.addItem(.separator())
    item(menu, "Come here", #selector(comeHere), pal)
    let others = pals.filter { $0 !== pal }
    let fight = item(menu, "1v1!", others.count > 1 ? nil : #selector(startFight(_:)), [pal] + others.prefix(1))
    if others.count > 1 {
      let who = NSMenu()
      who.autoenablesItems = false
      for o in others { item(who, o.friend.name, #selector(startFight(_:)), [pal, o]) }
      fight.submenu = who
    }
    fight.isEnabled = duel == nil && !isHidden
    menu.addItem(.separator())
    item(menu, "Spawn a friend", #selector(spawn)).isEnabled = pals.count < Friend.most
    if pal !== pals.first {
      item(menu, "Rename \(pal.friend.name)...", #selector(rename(_:)), pal)
      let paint = NSMenu()
      paint.autoenablesItems = false
      for (i, c) in Friend.colors.enumerated() {
        item(paint, c.0, #selector(recolor(_:)), pal, isOn: i == pal.friend.color).tag = i
      }
      item(menu, "Color", nil).submenu = paint
      item(menu, "Send \(pal.friend.name) home", #selector(sendHome(_:)), pal)
    } else if pals.count > 1 {
      item(menu, "Send everyone home", #selector(sendAllHome))
    }
    menu.addItem(.separator())
    item(menu, "1v1 each other at random", #selector(toggleFights), isOn: fightsAtRandom)
    item(menu, "Follow my mouse", #selector(toggleFollow), isOn: isFollowing)
    item(menu, "Talk", #selector(toggleTalk), isOn: isTalking)
    item(menu, "Hide", #selector(toggleHide), isOn: isHidden)
    menu.addItem(.separator())
    item(menu, "Quit", #selector(quit))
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
  @objc private func comeHere(_ sender: NSMenuItem) { (sender.representedObject as? Pal)?.brain.come(to: mouse) }
  @objc private func spawn() { _ = newFriend() }
  @objc private func rename(_ sender: NSMenuItem) {
    guard let pal = sender.representedObject as? Pal else { return }
    let box = NSAlert()
    box.messageText = "What should \(pal.friend.name) be called?"
    box.addButton(withTitle: "Rename")
    box.addButton(withTitle: "Cancel")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    field.stringValue = pal.friend.name
    box.accessoryView = field
    box.window.initialFirstResponder = field
    NSApp.activate(ignoringOtherApps: true)
    let answer = box.runModal()
    let name = String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Friend.longestName))
    if answer != .alertFirstButtonReturn || name.isEmpty { return }
    pal.friend.name = name
    save()
  }
  @objc private func recolor(_ sender: NSMenuItem) {
    (sender.representedObject as? Pal)?.friend.color = sender.tag
    save()
  }
  @objc private func sendHome(_ sender: NSMenuItem) {
    if let pal = sender.representedObject as? Pal { remove([pal]) }
  }
  @objc private func sendAllHome() { remove(Array(pals.dropFirst())) }
  private func remove(_ gone: [Pal]) {
    for g in gone {
      pickedUp(g)
      g.panel.orderOut(nil)
    }
    pals.removeAll { p in gone.contains { $0 === p } }
    spread()
    save()
  }
  @objc private func toggleFollow() {
    isFollowing.toggle()
    for p in pals { p.brain.follows = isFollowing }
    UserDefaults.standard.set(isFollowing, forKey: "follows")
  }
  @objc private func toggleTalk() {
    isTalking.toggle()
    for p in pals { p.brain.talks = isTalking }
    UserDefaults.standard.set(isTalking, forKey: "talks")
  }
  @objc private func toggleFights() {
    fightsAtRandom.toggle()
    UserDefaults.standard.set(fightsAtRandom, forKey: "fights")
  }
  @objc private func toggleHide() {
    isHidden.toggle()
    if isHidden { endDuel() }
    for p in pals { if isHidden { p.panel.orderOut(nil) } else { p.panel.orderFrontRegardless() } }
  }
  @objc private func quit() { NSApp.terminate(nil) }

  // MARK: Fights

  @objc private func startFight(_ sender: NSMenuItem) {
    guard let who = sender.representedObject as? [Pal], let one = who.first else { return }
    // On his own he calls a friend over first.
    guard let other = who.count > 1 ? who[1] : newFriend() else { return }
    fight(one, other)
  }
  private func fight(_ one: Pal, _ two: Pal) {
    if duel != nil || isHidden || one.brain.mode == .held || two.brain.mode == .held { return }
    ledges = World.look()
    // Where he stands if there is room to climb and shoot, else the bottom of that screen.
    var places: [Ledge] = []
    if let here = one.brain.spot, hasHeadroom(here) { places.append(here) }
    let floors = ledges.filter { $0.owner < 0 }
    places += floors.filter { $0.contains(one.brain.x) } + floors
    for place in places {
      if let d = Duel(one.brain, two.brain, on: place) {
        duel = d
        stageView.duel = d
        return
      }
    }
  }
  private func hasHeadroom(_ l: Ledge) -> Bool {
    let middle = NSPoint(x: (l.x0 + l.x1) / 2, y: l.y + 1)
    guard let s = NSScreen.screens.first(where: { $0.frame.contains(middle) }) else { return false }
    return l.y + 210 < Double(s.visibleFrame.maxY)
  }
  private func endDuel(_ line: String? = nil) {
    duel?.cancel(line)
    duel = nil
    stageView.duel = nil
    stage.orderOut(nil)
  }
  // Someone is taken out of his fight.
  func pickedUp(_ pal: Pal) {
    if let d = duel, d.fighters.contains(where: { $0.brain === pal.brain }) { endDuel(Duel.mugged.randomElement()) }
  }
  private func stepDuel(_ dt: Double, _ now: Double) {
    guard let d = duel else {
      if now < nextFight || pals.count < 2 || !(fightsAtRandom || isDemo) { return }
      nextFight = now + Double.random(in: 180...480)
      let two = isDemo ? pals : pals.shuffled()
      fight(two[0], two[1])
      return
    }
    let was = d.phase
    d.step(ledges, dt)
    if d.phase == .end && was == .fight {
      for p in pals where !d.fighters.contains(where: { $0.brain === p.brain }) && Bool.random() {
        p.brain.say(Duel.gasps.randomElement()!, for: 2.5)
      }
    }
    if d.phase == .over {
      endDuel()
      if isDemo { nextFight = now + 2 }
      return
    }
    if d.phase == .gather { return }
    let origin = NSPoint(x: (d.middle - Double(StageView.area.width) / 2).rounded(), y: d.ground.y.rounded())
    if origin != stage.frame.origin { stage.setFrameOrigin(origin) }
    stageView.needsDisplay = true
    if !stage.isVisible { stage.orderFrontRegardless() }
  }

  @objc private func tick() {
    let now = ProcessInfo.processInfo.systemUptime
    let dt = min(max(now - last, 0), 0.05)
    last = now
    if isHidden { return }
    if now - looked > 0.1 {
      looked = now
      ledges = World.look()
    }
    let p = NSEvent.mouseLocation
    mouse.at(Double(p.x), Double(p.y), now: now)
    for pal in pals { pal.brain.step(ledges, mouse, dt) }
    stepDuel(dt, now)
    for pal in pals { pal.show(mouse) }
  }
}
