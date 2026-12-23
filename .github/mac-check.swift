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

let a = CommandLine.arguments
switch a[1] {
case "where":
  if let p = pet() { print("Clawd is at \(Int(p.x)), \(Int(p.y))") } else { print("Clawd is NOT on the screen"); exit(1) }
case "move":
  post(.mouseMoved, CGPoint(x: Double(a[2])!, y: Double(a[3])!))
case "menu":
  guard let p = pet() else { exit(1) }
  post(.mouseMoved, p); post(.rightMouseDown, p, .right); post(.rightMouseUp, p, .right)
case "first":
  // The first item of the open menu.
  for code in [125, 36] as [CGKeyCode] {
    CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap); usleep(60_000)
    CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap); usleep(200_000)
  }
case "type":
  for u in a[2].utf16 {
    var ch = u
    for isDown in [true, false] {
      let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
      e?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &ch); e?.post(tap: .cghidEventTap); usleep(15_000)
    }
  }
  for isDown in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: isDown)?.post(tap: .cghidEventTap); usleep(60_000) }
case "pickup":
  guard let p = pet() else { exit(1) }
  post(.mouseMoved, p); post(.leftMouseDown, p)
  for i in 1...10 { post(.leftMouseDragged, CGPoint(x: p.x + Double(i) * 15, y: p.y - Double(i) * 25)) }
  // Held here until "drop".
case "drop":
  post(.leftMouseUp, CGEvent(source: nil)?.location ?? .zero)
default: exit(2)
}
