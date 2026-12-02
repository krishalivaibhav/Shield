// PilotGlow: draws a pulsing orange glow around the Safari tab Claude is working in
// (and a steady amber outline around tabs waiting for the user), right on Safari's tab bar.
// ShieldPilot marks those tabs with an invisible character at the start of the page title
// (U+2063 = Claude's tab, U+2064 = a step for the user); this helper finds them through the
// macOS Accessibility API and floats a click-through overlay window over each tab button.
import Cocoa
import ApplicationServices

let AGENT = UnicodeScalar(0x2063)!
let STEP = UnicodeScalar(0x2064)!
let DUMP = CommandLine.arguments.contains("--dump")

func ax(_ e: AXUIElement, _ a: String) -> AnyObject? {
  var v: AnyObject?
  return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
}
func kids(_ e: AXUIElement) -> [AXUIElement] { (ax(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
func axFrame(_ e: AXUIElement) -> CGRect? {
  guard let p = ax(e, kAXPositionAttribute), let s = ax(e, kAXSizeAttribute) else { return nil }
  var pt = CGPoint.zero, sz = CGSize.zero
  AXValueGetValue(p as! AXValue, .cgPoint, &pt); AXValueGetValue(s as! AXValue, .cgSize, &sz)
  return CGRect(origin: pt, size: sz)
}

final class Glow {
  let win: NSPanel
  let ring = CAShapeLayer()
  let agent: Bool
  static let pad: CGFloat = 10
  init(agent: Bool) {
    self.agent = agent
    win = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    win.isOpaque = false; win.backgroundColor = .clear; win.hasShadow = false; win.ignoresMouseEvents = true
    // Above Safari's fullscreen toolbar (which slides down over the page) as well as normal windows.
    win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 1)
    win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    let v = NSView(); v.wantsLayer = true; win.contentView = v
    let color = agent ? NSColor(srgbRed: 0.91, green: 0.52, blue: 0.36, alpha: 1) : NSColor(srgbRed: 1, green: 0.62, blue: 0.04, alpha: 1)
    ring.fillColor = nil
    ring.strokeColor = color.cgColor
    ring.lineWidth = agent ? 2.5 : 1.75
    ring.shadowColor = color.cgColor; ring.shadowOpacity = 1; ring.shadowOffset = .zero
    ring.shadowRadius = agent ? 8 : 3
    v.layer!.addSublayer(ring)
    if agent && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let ease = CAMediaTimingFunction(name: .easeInEaseOut)
      let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 1; o.toValue = 0.35
      let r = CABasicAnimation(keyPath: "shadowRadius"); r.fromValue = 10; r.toValue = 3
      let g = CAAnimationGroup(); g.animations = [o, r]; g.duration = 1.0; g.autoreverses = true
      g.repeatCount = .infinity; g.timingFunction = ease
      ring.add(g, forKey: "pulse")
    }
  }
  func show(_ t: CGRect) {
    guard let primary = NSScreen.screens.first else { hide(); return }
    let H = primary.frame.height     // AX is top-left of the primary display; Cocoa is bottom-left
    let p = Glow.pad
    let r = CGRect(x: t.minX - p, y: H - t.maxY - p, width: t.width + 2 * p, height: t.height + 2 * p).integral
    if win.frame != r { win.setFrame(r, display: false) }
    CATransaction.begin(); CATransaction.setDisableActions(true)
    ring.frame = CGRect(origin: .zero, size: r.size)
    let inner = CGRect(x: p - 1, y: p - 1, width: t.width + 2, height: t.height + 2)
    ring.path = CGPath(roundedRect: inner, cornerWidth: 10, cornerHeight: 10, transform: nil)
    CATransaction.commit()
    if !win.isVisible { win.orderFrontRegardless() }
  }
  func hide() { if win.isVisible { win.orderOut(nil) } }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
_ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)

let agentGlow = Glow(agent: true)
var stepGlows: [Glow] = []
func hideAll() { agentGlow.hide(); stepGlows.forEach { $0.hide() } }

// The tab bar is a child of the browser window normally, but of a separate toolbar window in
// fullscreen; so look through every Safari window (focused first) a few levels deep.
func findTabBar(_ appEl: AXUIElement) -> AXUIElement? {
  var wins: [AXUIElement] = []
  if let f = ax(appEl, kAXFocusedWindowAttribute) { wins.append(f as! AXUIElement) }
  wins += (ax(appEl, kAXWindowsAttribute) as? [AXUIElement]) ?? []
  for w in wins {
    var level = [w]
    for _ in 0..<4 {
      var next: [AXUIElement] = []
      for e in level {
        for c in kids(e) {
          if ((ax(c, kAXDescriptionAttribute) as? String) ?? "").hasPrefix("Tab bar") { return c }
          if (ax(c, kAXRoleAttribute) as? String) != "AXWebArea" { next.append(c) }
        }
      }
      level = next
    }
  }
  return nil
}

func onScreen(_ ax: CGRect) -> Bool {
  guard let primary = NSScreen.screens.first else { return false }
  let r = CGRect(x: ax.minX, y: primary.frame.height - ax.maxY, width: ax.width, height: ax.height)
  return NSScreen.screens.contains { $0.frame.intersects(r) }
}

func tick() {
  guard AXIsProcessTrusted(),
        let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == "com.apple.Safari" else { hideAll(); return }
  let appEl = AXUIElementCreateApplication(front.processIdentifier)
  // The bar must be on some display (Safari's hidden fullscreen toolbar sits off-screen); works for
  // displays above/left of the primary too, where AX coordinates go negative.
  guard let bar = findTabBar(appEl), let barFrame = axFrame(bar), onScreen(barFrame) else { hideAll(); if DUMP { print("no tab bar") }; return }
  var agentRect: CGRect? = nil
  var steps: [CGRect] = []
  for t in kids(bar) {
    let title = (ax(t, kAXTitleAttribute) as? String) ?? ""
    let desc = (ax(t, kAXDescriptionAttribute) as? String) ?? ""
    let first = title.unicodeScalars.first ?? desc.unicodeScalars.first
    if DUMP, let s = first, s == AGENT || s == STEP { print(s == AGENT ? "agent" : "step", axFrame(t) ?? .zero, title.prefix(30)) }
    guard let s = first, s == AGENT || s == STEP, let f = axFrame(t), f.width > 4, barFrame.intersects(f) else { continue }
    if s == AGENT { agentRect = f } else { steps.append(f) }
  }
  if DUMP { print("bar", barFrame, "agent", agentRect as Any, "steps", steps); exit(0) }
  if let a = agentRect { agentGlow.show(a) } else { agentGlow.hide() }
  while stepGlows.count < steps.count { stepGlows.append(Glow(agent: false)) }
  for (i, g) in stepGlows.enumerated() { if i < steps.count { g.show(steps[i]) } else { g.hide() } }
}

let timer = Timer(timeInterval: 0.2, repeats: true) { _ in tick() }
RunLoop.main.add(timer, forMode: .common)
app.run()
