// Finds Clawd on the screen and uses the mouse and keyboard on him, for the screenshot check.
import AppKit

func pet() -> CGPoint? {
  let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
  for w in list where w[kCGWindowOwnerName as String] as? String == "Clawd" {
    guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
    // His own window is 260 by 150, with him at the bottom in the middle.
    if r.width == 260 && r.height == 150 { return CGPoint(x: r.midX, y: r.maxY - 16) }
  }
  return nil
}
func post(_ type: CGEventType, _ p: CGPoint, _ button: CGMouseButton = .left) {
  CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: button)?.post(tap: .cghidEventTap)
  usleep(60_000)
}
func click(_ p: CGPoint) { post(.mouseMoved, p); post(.leftMouseDown, p); post(.leftMouseUp, p) }

func press(_ key: CGKeyCode) {
  for isDown in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)?.post(tap: .cghidEventTap); usleep(60_000) }
}
func type(_ text: String) {
  for u in text.utf16 {
    var ch = u
    for isDown in [true, false] {
      let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
      e?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &ch); e?.post(tap: .cghidEventTap); usleep(15_000)
    }
  }
}

let a = CommandLine.arguments
switch a[1] {
case "where":
  if let p = pet() { print("a pet is at \(Int(p.x)), \(Int(p.y))") } else { print("no pet on the screen"); exit(1) }
case "move":
  post(.mouseMoved, CGPoint(x: Double(a[2])!, y: Double(a[3])!))
case "menu":
  guard let p = pet() else { exit(1) }
  post(.mouseMoved, p); post(.rightMouseDown, p, .right); post(.rightMouseUp, p, .right)
case "pick":
  // Chooses an item of the open menu by the start of its name.
  type(a[2]); usleep(300_000); press(36)
case "type":
  type(a[2]); press(36)
case "pickup":
  guard let p = pet() else { exit(1) }
  post(.mouseMoved, p); post(.leftMouseDown, p)
  for i in 1...10 { post(.leftMouseDragged, CGPoint(x: p.x + Double(i) * 15, y: max(60, p.y - Double(i) * 25))) }
  // Held here until "drop".
case "carry":
  // Picks him up and lets go of him at a place.
  guard let p = pet() else { exit(1) }
  let to = CGPoint(x: Double(a[2])!, y: Double(a[3])!)
  post(.mouseMoved, p); post(.leftMouseDown, p)
  for i in 1...10 { post(.leftMouseDragged, CGPoint(x: p.x + (to.x - p.x) * Double(i) / 10, y: p.y + (to.y - p.y) * Double(i) / 10)) }
  usleep(300_000); post(.leftMouseUp, to)
case "drop":
  post(.leftMouseUp, CGEvent(source: nil)?.location ?? .zero)
default: exit(2)
}
