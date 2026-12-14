import Carbon.HIToolbox
import Cocoa

// Each rectangle is expressed in twelfths, from the top left.
struct Tile {
  let x, y, width, height: Int
  init(_ x: Int, _ y: Int, _ width: Int, _ height: Int) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }
  func frame(_ area: CGRect) -> CGRect {
    func edge(_ n: Int, _ length: CGFloat) -> CGFloat { (CGFloat(n) * length / 12).rounded() }
    let left = edge(x, area.width)
    let top = edge(y, area.height)
    return CGRect(
      x: area.minX + left, y: area.minY + top,
      width: edge(x + width, area.width) - left, height: edge(y + height, area.height) - top)
  }
}
typealias Binding = (code: UInt32, key: String, name: String, tile: Tile?)
let bindings: [Binding] = [
  (49, "Space", "Show grid", nil),
  (4, "H", "Left half", Tile(0, 0, 6, 12)), (37, "L", "Right half", Tile(6, 0, 6, 12)),
  (8, "C", "Center half", Tile(3, 0, 6, 12)), (3, "F", "Fill", Tile(0, 0, 12, 12)),
  (0, "A", "Left third", Tile(0, 0, 4, 12)), (1, "S", "Center third", Tile(4, 0, 4, 12)),
  (2, "D", "Right third", Tile(8, 0, 4, 12)),
  (12, "Q", "Quarter 1", Tile(0, 0, 3, 12)), (13, "W", "Quarter 2", Tile(3, 0, 3, 12)),
  (14, "E", "Quarter 3", Tile(6, 0, 3, 12)), (15, "R", "Quarter 4", Tile(9, 0, 3, 12)),
  (17, "T", "Top third", Tile(0, 0, 12, 4)), (5, "G", "Middle third", Tile(0, 4, 12, 4)),
  (11, "B", "Bottom third", Tile(0, 8, 12, 4)), (31, "O", "Top right", Tile(6, 0, 6, 6)),
  (35, "P", "Top right third", Tile(8, 0, 4, 6)), (45, "N", "Bottom right", Tile(6, 6, 6, 6)),
  (46, "M", "Bottom right third", Tile(8, 6, 4, 6)), (7, "X", "Bottom left", Tile(0, 6, 6, 6)),
  (6, "Z", "Bottom left third", Tile(0, 6, 4, 6)),
]
if CommandLine.arguments.contains("--test") {
  precondition(Set(bindings.map { $0.code }).count == 21)
  for area in [
    CGRect(x: -1729, y: -55, width: 1729, height: 935),
    CGRect(x: 0, y: 25, width: 5120, height: 1410),
  ] {
    for row in 0..<12 {
      var cursor = area.minX
      for col in 0..<12 {
        let r = Tile(col, row, 1, 1).frame(area)
        precondition(area.contains(r) && cursor == r.minX)
        cursor = r.maxX
      }
      precondition(cursor == area.maxX)
    }
    for b in bindings.dropFirst() { precondition(area.contains(b.tile!.frame(area))) }
  }
  for b in bindings.dropFirst() {
    let t = b.tile!
    print(b.code, t.x, t.y, t.width, t.height)
  }
  exit(0)
}
func flip(_ r: CGRect) -> CGRect {
  CGRect(x: r.minX, y: NSScreen.screens[0].frame.maxY - r.maxY, width: r.width, height: r.height)
}
func attr(_ obj: AXUIElement, _ key: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(obj, key as CFString, &value) == .success else { return nil }
  return value
}
func focused() -> AXUIElement? {
  guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
    let w = attr(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute),
    CFGetTypeID(w) == AXUIElementGetTypeID()
  else { return nil }
  return (w as! AXUIElement)
}
func bounds(_ w: AXUIElement) -> CGRect? {
  var p = CGPoint.zero
  var s = CGSize.zero
  guard let a = attr(w, kAXPositionAttribute), let b = attr(w, kAXSizeAttribute),
    AXValueGetValue(a as! AXValue, .cgPoint, &p), AXValueGetValue(b as! AXValue, .cgSize, &s)
  else { return nil }
  return CGRect(origin: p, size: s)
}
func place(_ w: AXUIElement, _ frame: CGRect) -> Bool {
  var p = frame.origin
  var s = frame.size
  let pos = AXValueCreate(.cgPoint, &p)!
  let size = AXValueCreate(.cgSize, &s)!
  func set(_ key: String, _ value: AXValue) {
    AXUIElementSetAttributeValue(w, key as CFString, value)
  }
  set(kAXSizeAttribute, size)
  set(kAXPositionAttribute, pos)
  set(kAXSizeAttribute, size)
  set(kAXPositionAttribute, pos)
  guard let actual = bounds(w) else { return false }
  return abs(actual.minX - frame.minX) < 3 && abs(actual.minY - frame.minY) < 3
    && abs(actual.width - frame.width) < 3 && abs(actual.height - frame.height) < 3
}
func makePanel(_ rect: CGRect) -> NSPanel {
  let p = NSPanel(
    contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  p.isOpaque = false
  p.backgroundColor = .clear
  p.level = .floating
  p.hidesOnDeactivate = false
  p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
  return p
}
class Grid: NSView {
  var n = 6
  var anchor: Int?, tip: Int?
  var select: ((Tile, Bool) -> Void)?
  override var isFlipped: Bool { true }
  func cell(_ e: NSEvent) -> Int {
    let p = convert(e.locationInWindow, from: nil)
    func index(_ v: CGFloat, _ span: CGFloat) -> Int {
      min(n - 1, max(0, Int(v * CGFloat(n) / span)))
    }
    return index(p.y, bounds.height) * n + index(p.x, bounds.width)
  }
  var tile: Tile? {
    guard let a = anchor, let b = tip else { return nil }
    let m = 12 / n
    return Tile(
      min(a % n, b % n) * m, min(a / n, b / n) * m, (abs(a % n - b % n) + 1) * m,
      (abs(a / n - b / n) + 1) * m)
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with e: NSEvent) {
    anchor = cell(e)
    mouseDragged(with: e)
  }
  override func mouseDragged(with e: NSEvent) {
    tip = cell(e)
    needsDisplay = true
    if let t = tile { select?(t, false) }
  }
  override func mouseUp(with e: NSEvent) {
    tip = cell(e)
    if let t = tile { select?(t, true) }
  }
  override func draw(_ dirtyRect: NSRect) {
    let selected = tile?.frame(bounds) ?? .zero
    let w = bounds.width / CGFloat(n)
    let h = bounds.height / CGFloat(n)
    for i in 0..<(n * n) {
      let r = CGRect(x: CGFloat(i % n) * w, y: CGFloat(i / n) * h, width: w, height: h)
      (selected.contains(CGPoint(x: r.midX, y: r.midY))
        ? NSColor.systemTeal : NSColor(white: 1, alpha: 0.18)).setFill()
      NSBezierPath(roundedRect: r.insetBy(dx: 2, dy: 2), xRadius: 4, yRadius: 4).fill()
    }
  }
}
let app = NSApplication.shared
let manager = Manager()
class Manager: NSObject, NSApplicationDelegate {
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  var refs = [Int: EventHotKeyRef]()
  var panels = [NSPanel]()
  var preview: NSPanel?
  var last: (AXUIElement, Int, CGRect)?
  var trusted = false
  var monitor: Any?
  func applicationDidFinishLaunching(_ notification: Notification) {
    if CommandLine.arguments.contains("--smoke") {
      let test = NSWindow(
        contentRect: NSRect(x: 100, y: 100, width: 450, height: 400),
        styleMask: [.titled, .resizable], backing: .buffered, defer: false)
      test.title = "PaneGrid test"
      test.makeKeyAndOrderFront(nil)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
        let own = AXUIElementCreateApplication(getpid())
        guard let windows = attr(own, kAXWindowsAttribute) as? [AXUIElement], let w = windows.first
        else {
          print("No AX test window")
          exit(2)
        }
        let target = Tile(0, 0, 6, 12).frame(flip(NSScreen.screens[0].visibleFrame))
        let ok = place(w, target)
        print("AX resize", ok, "actual", bounds(w) as Any, "expected", target)
        self.show(w)
        let grid = self.panels[0].contentView!.subviews.compactMap { $0 as? Grid }.first!
        grid.anchor = 35
        grid.tip = 3
        let right = Tile(6, 0, 6, 12).frame(flip(NSScreen.screens[0].visibleFrame))
        grid.select!(grid.tile!, false)
        grid.select!(grid.tile!, true)
        print("Grid resize", bounds(w) == right)
        let gridOK = bounds(w) == right
        exit(ok && gridOK ? 0 : 3)
      }
      return
    }
    status.button?.image = NSImage(
      systemSymbolName: "square.grid.3x3", accessibilityDescription: "PaneGrid")
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr
        else { return OSStatus(eventNotHandledErr) }
        manager.run(Int(id.id))
        return noErr
      }, 1, &spec, nil, nil)
    refresh()
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
      if self.trusted != AXIsProcessTrusted() {
        self.refresh()
      }
    }
    if !trusted { permission() }
  }
  @objc func permission() {
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
  }
  func register(_ code: UInt32, _ modifiers: UInt32, _ i: Int) {
    var ref: EventHotKeyRef?
    let id = EventHotKeyID(signature: 0x5047_5244, id: UInt32(i))
    if RegisterEventHotKey(code, modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr {
      refs[i] = ref
    }
  }
  @objc func refresh() {
    dismiss()
    for ref in refs.values { UnregisterEventHotKey(ref) }
    refs.removeAll()
    trusted = AXIsProcessTrusted()
    let menu = NSMenu()
    func item(_ title: String, _ action: Selector? = nil) -> NSMenuItem {
      let m = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      m.target = self
      return m
    }
    if !trusted {
      _ = item("Allow Accessibility…", #selector(permission))
    } else {
      for (i, b) in bindings.enumerated() {
        register(b.code, UInt32(controlKey | shiftKey), i)
        let label = refs[i] == nil ? "Unavailable" : "⌃⇧"
        let m = item("\(b.name)     \(label) \(b.key)", #selector(pick(_:)))
        m.tag = i
        if i == 0 { menu.addItem(.separator()) }
      }
      menu.addItem(.separator())
      _ = item("Retry shortcuts", #selector(refresh))
    }
    status.button?.title = refs.count == bindings.count ? "" : " !"
    status.button?.toolTip = "PaneGrid 1.0 · \(refs.count)/21 shortcuts"
    _ = item("Quit PaneGrid", #selector(quit))
    status.menu = menu
    UserDefaults.standard.set(
      "trusted=\(trusted) registered=\(refs.count)", forKey: "PaneGridStatus")
  }
  @objc func quit() { app.terminate(nil) }
  @objc func pick(_ sender: NSMenuItem) { DispatchQueue.main.async { self.run(sender.tag) } }
  func dismiss() {
    if let ref = refs.removeValue(forKey: 99) { UnregisterEventHotKey(ref) }
    if let m = monitor {
      NSEvent.removeMonitor(m)
      monitor = nil
    }
    panels.forEach { $0.orderOut(nil) }
    panels = []
    preview?.orderOut(nil)
    preview = nil
  }
  func run(_ i: Int) {
    let shown = !panels.isEmpty
    dismiss()
    guard bindings.indices.contains(i), !(shown && i == 0) else { return }
    guard let w = focused(), let r = bounds(w) else {
      NSSound.beep()
      return
    }
    if let tile = bindings[i].tile {
      let screens = NSScreen.screens
      func overlap(_ j: Int) -> CGFloat {
        let part = flip(screens[j].frame).intersection(r)
        return part.width * part.height
      }
      var j = screens.indices.max { overlap($0) < overlap($1) } ?? 0
      if let (prev, key, rect) = last, CFEqual(prev, w), key == i, r == rect {
        j = (j + 1) % screens.count
      }
      let target = tile.frame(flip(screens[j].visibleFrame))
      if !place(w, target), bounds(w) == r && r != target { NSSound.beep() }
      if let actual = bounds(w) { last = (w, i, actual) }
    } else {
      last = nil
      show(w)
    }
  }
  func show(_ window: AXUIElement) {
    register(53, 0, 99)
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
      self.dismiss()
    }
    let shade = makePanel(.zero)
    shade.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
    shade.ignoresMouseEvents = true
    shade.backgroundColor = NSColor.systemTeal.withAlphaComponent(0.28)
    preview = shade
    for screen in NSScreen.screens {
      let area = screen.visibleFrame
      let p = makePanel(CGRect(x: area.midX - 194, y: area.midY - 143, width: 388, height: 286))
      p.hasShadow = true
      let v = p.contentView!
      v.wantsLayer = true
      v.layer?.cornerRadius = 16
      v.layer?.backgroundColor = NSColor(white: 0.09, alpha: 0.96).cgColor
      let title = NSTextField(labelWithString: "PaneGrid")
      title.font = .boldSystemFont(ofSize: 16)
      title.textColor = .white
      title.frame = CGRect(x: 18, y: 247, width: 146, height: 23)
      v.addSubview(title)
      let grid = Grid(frame: CGRect(x: 16, y: 16, width: 356, height: 220))
      let toggle = NSSegmentedControl(
        labels: ["6 × 6", "12 × 12"], trackingMode: .selectOne, target: self,
        action: #selector(change(_:)))
      toggle.selectedSegment = 0
      toggle.frame = CGRect(x: 215, y: 244, width: 156, height: 28)
      v.addSubview(toggle)
      grid.select = { [weak self] tile, done in
        let target = tile.frame(flip(area))
        if done {
          self?.dismiss()
          let old = bounds(window)
          if !place(window, target), bounds(window) == old { NSSound.beep() }
        } else {
          shade.setFrame(flip(target), display: true)
          shade.orderFrontRegardless()
        }
      }
      v.addSubview(grid)
      panels.append(p)
      p.orderFrontRegardless()
    }
  }
  @objc func change(_ sender: NSSegmentedControl) {
    guard let grid = sender.superview?.subviews.compactMap({ $0 as? Grid }).first else { return }
    grid.n = sender.selectedSegment == 0 ? 6 : 12
    grid.anchor = nil
    grid.needsDisplay = true
  }
}
app.delegate = manager
app.run()
