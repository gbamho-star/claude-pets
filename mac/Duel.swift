// A 1v1 between two pets: they run to a spot, talk trash, then shoot, build and
// climb until one is out. Nothing here draws; Pets.swift does that.
import Foundation

final class Fighter {
  enum Act { case stand, move, spray, pump, build, crank, heal, jump, out, dance }
  let brain: Brain
  weak var foe: Fighter!
  var health = 100.0
  var shield = 100.0
  var act = Act.stand
  var actFor = 0.0
  var wait = 0.3
  var shotsLeft = 0
  var x = 0.0
  var height = 0.0  // how far above the ground he is, without a jump
  var jumpFor = -1.0
  var level = 0
  var moveTo = 0.0
  var wall = 0.0  // the strength left in the wall in front of him
  var hasHealed = false
  var hurtAt = -9.0
  var firedAt = -9.0
  var hasPump = false

  init(_ brain: Brain) { self.brain = brain }
  var isOut: Bool { return health <= 0 }
  var facing: Double { return foe.x >= x ? 1 : -1 }
  var lift: Double {
    if jumpFor < 0 { return height }
    let t = jumpFor / Duel.jumpTakes
    return height + 4 * 34 * t * (1 - t)
  }
}

struct Tracer {
  var x0: Double
  var y0: Double
  var x1: Double
  var y1: Double
  var at: Double
  var isPump: Bool
}
struct Pop {
  enum Kind { case shield, health, big, heal }
  var x: Double
  var y: Double
  var at: Double
  var text: String
  var kind: Kind
}

final class Duel {
  enum Phase { case gather, ready, fight, end, over }
  static let step = 24.0  // the height of one crate
  static let wallAt = 32.0
  static let wallHigh = 42.0
  static let wallHealth = 90.0
  static let jumpTakes = 0.55
  static let reach = 170.0
  static let endsAfter = 5.2
  static let goneAfter = 2.15

  static let dares = ["1v1 me {0}", "box fight. now.", "{0} is a bot", "1v1, no healing", "pull up {0}"]
  static let bets = ["bet.", "you're free", "light work", "say less", "ok default"]
  static let gloats = ["ez", "sit.", "get good", "1 pump lol", "too free", "gg go next"]
  static let excuses = ["lag.", "my mouse slipped", "I was AFK", "lucky pump", "rematch.", "he's cheating"]
  static let gasps = ["CLIPPED", "OHHH", "he's cracked", "sheesh"]
  static let mugged = ["third party??", "who is THAT", "report that guy", "not fair!!"]

  let a: Fighter
  let b: Fighter
  private(set) var phase = Phase.gather
  private(set) var clock = 0.0
  private(set) var phaseFor = 0.0
  private(set) var ground: Ledge
  private(set) var middle: Double
  private(set) var half: Double
  private(set) var tracers: [Tracer] = []
  private(set) var pops: [Pop] = []
  private(set) var winner: Fighter?
  private var hasDared = false
  private var hasReplied = false
  private var hasGloated = false

  var fighters: [Fighter] { return [a, b] }
  var loser: Fighter? { return winner.map { $0 === a ? b : a } }

  // Nil when there is not enough room there.
  init?(_ first: Brain, _ second: Brain, on ledge: Ledge) {
    half = min(Duel.reach, (ledge.x1 - ledge.x0 - Brain.width) / 2)
    if half < 80 { return nil }
    ground = ledge
    let edge = half + Brain.width / 2
    middle = min(max((first.x + second.x) / 2, ledge.x0 + edge), ledge.x1 - edge)
    a = Fighter(first)
    b = Fighter(second)
    a.foe = b
    b.foe = a
    let isLeft = first.x <= second.x
    a.x = middle + (isLeft ? -1 : 1) * half * 0.75
    b.x = middle + (isLeft ? 1 : -1) * half * 0.75
    for f in fighters { f.brain.send(to: ledge.owner, x: f.x) }
  }

  func cancel(_ line: String? = nil) {
    if phase == .over { return }
    phase = .over
    for f in fighters {
      f.brain.endFight()
      if let l = line { f.brain.say(l) }
    }
  }

  private func enter(_ next: Phase) {
    phase = next
    phaseFor = 0
  }

  func step(_ ledges: [Ledge], _ dt: Double) {
    if phase == .over { return }
    clock += dt
    phaseFor += dt
    // They ride along when their window moves, and stop when it closes or gets too small.
    guard let still = ledges.first(where: { $0.owner == ground.owner && $0.contains(middle + $0.x0Shift(ground)) }) else {
      cancel(Duel.mugged.randomElement())
      return
    }
    let shift = still.x0Shift(ground)
    if shift != 0 || still.y != ground.y {
      middle += shift
      for f in fighters {
        f.x += shift
        f.moveTo += shift
        if phase == .gather { f.brain.send(to: still.owner, x: f.x) }
      }
      for i in tracers.indices {
        tracers[i].x0 += shift
        tracers[i].x1 += shift
      }
    }
    ground = still
    if still.x0 > middle - half || still.x1 < middle + half {
      cancel(Duel.mugged.randomElement())
      return
    }
    tracers.removeAll { clock - $0.at > 0.12 }
    pops.removeAll { clock - $0.at > 0.9 }

    switch phase {
    case .over: return
    case .gather:
      if a.brain.hasArrived && b.brain.hasArrived {
        for f in fighters { f.brain.startFight() }
        enter(.ready)
      } else if phaseFor > 12 {
        cancel()
        return
      }
    case .ready:
      if phaseFor > 0.2 && !hasDared {
        hasDared = true
        a.brain.say(Duel.dares.randomElement()!.replacingOccurrences(of: "{0}", with: b.brain.name), for: 1.6)
      }
      if phaseFor > 1.4 && !hasReplied {
        hasReplied = true
        b.brain.say(Duel.bets.randomElement()!, for: 1.3)
      }
      if phaseFor > 2.8 { enter(.fight) }
    case .fight:
      live(a, dt)
      if phase == .fight { live(b, dt) }
    case .end:
      if let w = winner, phaseFor > 0.8, !hasGloated {
        hasGloated = true
        w.brain.say(Duel.gloats.randomElement()!, for: 3)
      }
      if phaseFor > Duel.endsAfter {
        finish()
        return
      }
    }
    for f in fighters where phase != .gather { place(f, dt) }
  }

  private func live(_ f: Fighter, _ dt: Double) {
    f.actFor += dt
    switch f.act {
    case .stand:
      f.wait -= dt
      if f.wait <= 0 { decide(f) }
    case .move:
      let gap = f.moveTo - f.x
      let pace = 170 * dt
      if abs(gap) <= pace || abs(f.foe.x - f.x - gap / max(abs(gap), 1) * pace) < 56 {
        rest(f)
      } else {
        f.x += gap > 0 ? pace : -pace
      }
    case .spray:
      if f.actFor >= 0.12 {
        f.actFor = 0
        fire(f)
        f.shotsLeft -= 1
        if phase == .fight && f.shotsLeft <= 0 { rest(f) }
      }
    case .pump:
      if f.actFor >= 0.32 && f.shotsLeft > 0 {
        f.shotsLeft = 0
        fire(f)
      }
      if phase == .fight && f.actFor >= 0.7 { rest(f) }
    case .build:
      if f.actFor >= 0.22 {
        f.wall = Duel.wallHealth
        rest(f)
      }
    case .crank:
      if f.actFor >= 0.3 { rest(f) }
    case .heal:
      if f.actFor >= 1.5 {
        f.health = min(100, f.health + 50)
        pop(f, "+50", .heal)
        rest(f)
      }
    case .jump:
      if f.jumpFor < 0 { rest(f) }
    case .out, .dance: break
    }
  }

  private func rest(_ f: Fighter) {
    if f.isOut { return }
    f.act = .stand
    f.actFor = 0
    f.wait = Double.random(in: 0.1...0.4)
  }

  private func decide(_ f: Fighter) {
    let gap = abs(f.foe.x - f.x)
    let dice = Double.random(in: 0..<1)
    f.actFor = 0
    if !f.hasHealed && f.health < 45 && f.shield <= 0 && dice < 0.5 {
      f.hasHealed = true
      f.act = .heal
    } else if gap < 120 && dice < 0.55 {
      f.act = .pump
      f.hasPump = true
      f.shotsLeft = 1
    } else if dice < 0.45 {
      f.act = .spray
      f.hasPump = false
      f.shotsLeft = Int.random(in: 4...7)
    } else if dice < 0.6 && f.wall <= 0 {
      f.act = .build
    } else if dice < 0.72 && f.level < 3 {
      f.act = .crank
      f.level += 1
      f.wall = 0
    } else if dice < 0.92 {
      // Stepping off his crates, he leaves the wall behind too.
      let toFoe = Double.random(in: 0..<1) < 0.65
      let way = toFoe ? f.facing : -f.facing
      f.moveTo = min(max(f.x + way * Double.random(in: 50...130), middle - half), middle + half)
      f.level = 0
      f.wall = 0
      f.act = .move
    } else {
      f.act = .jump
      f.jumpFor = 0
    }
  }

  // The wall `f` stands behind, and where it is.
  func wallX(_ f: Fighter) -> Double { return f.x + f.facing * Duel.wallAt }

  private func fire(_ f: Fighter) {
    let foe = f.foe!
    f.firedAt = clock
    let x0 = f.x + f.facing * 34
    let y0 = f.lift + 14
    var x1 = foe.x
    var y1 = foe.lift + 16
    if foe.wall > 0 {
      let wx = wallX(foe)
      let t = abs(x1 - x0) < 1 ? 1 : (wx - x0) / (x1 - x0)
      let y = y0 + (y1 - y0) * t
      if t > 0 && t < 1 && y >= foe.height && y <= foe.height + Duel.wallHigh {
        foe.wall -= f.hasPump ? 60 : 15
        tracers.append(Tracer(x0: x0, y0: y0, x1: wx, y1: y, at: clock, isPump: f.hasPump))
        return
      }
    }
    let isHit = Double.random(in: 0..<1) < (f.hasPump ? 0.62 : 0.4) && foe.jumpFor < 0
    if !isHit {
      x1 += f.facing * 60
      y1 += Double.random(in: 14...40)
    }
    tracers.append(Tracer(x0: x0, y0: y0, x1: x1, y1: y1, at: clock, isPump: f.hasPump))
    if !isHit { return }
    // A long fight gets deadlier, so that every fight ends.
    let much = phaseFor > 25 ? 2.0 : 1.0
    hurt(foe, by: (f.hasPump ? Double.random(in: 45...95) : Double.random(in: 7...14)).rounded() * much, isBig: f.hasPump)
  }

  private func hurt(_ f: Fighter, by damage: Double, isBig: Bool) {
    let kind: Pop.Kind = isBig ? .big : f.shield > 0 ? .shield : .health
    let onShield = min(f.shield, damage)
    f.shield -= onShield
    f.health = max(0, f.health - (damage - onShield))
    f.hurtAt = clock
    pop(f, String(Int(damage)), kind)
    if f.act == .heal { rest(f) }
    if !f.isOut { return }
    winner = f.foe
    f.act = .out
    f.level = 0
    f.wall = 0
    f.jumpFor = -1
    f.foe.act = .dance
    f.foe.level = 0
    f.foe.wall = 0
    enter(.end)
  }

  private func pop(_ f: Fighter, _ text: String, _ kind: Pop.Kind) {
    pops.append(Pop(x: f.x + Double.random(in: -12...12), y: f.lift + 44, at: clock, text: text, kind: kind))
  }

  // Puts his body where the fight says he is.
  private func place(_ f: Fighter, _ dt: Double) {
    let to = Double(f.level) * Duel.step
    let pace = 190 * dt
    f.height = abs(to - f.height) <= pace ? to : f.height + (to > f.height ? pace : -pace)
    if f.jumpFor >= 0 {
      f.jumpFor += dt
      if f.jumpFor >= Duel.jumpTakes { f.jumpFor = -1 }
    }
    var p = Pose()
    p.look = Int(f.facing)
    var up = f.lift
    var alpha = 1.0
    switch f.act {
    case .move: p.feet = Int(clock * 10) % 2 == 0 ? .stepA : .stepB
    case .jump: p.feet = .air
    case .heal: p.feet = .sit
    case .dance:
      p.feet = Int(clock * 7) % 2 == 0 ? .stepA : .stepB
      p.look = Int(clock * 3.5) % 2 == 0 ? 1 : -1
      up += abs(sin(clock * 11)) * 7
    case .out:
      // Lifted out in a beam of light.
      p.feet = .air
      p.eyes = .shut
      let t = min(phaseFor / Duel.goneAfter, 1)
      up += t * 46
      alpha = 1 - t
    default: break
    }
    if clock - f.hurtAt < 0.12 { p.eyes = .wide }
    f.brain.fight(x: f.x, y: ground.y + up, pose: p, alpha: alpha)
  }

  private func finish() {
    guard let w = winner, let l = loser else { return }
    phase = .over
    w.brain.endFight()
    l.brain.endFight()
    // Back from the lobby.
    l.brain.drop(x: middle, y: ground.y + 160)
    l.brain.say(Duel.excuses.randomElement()!)
  }
}
