import Carbon.HIToolbox
import Cocoa
import WebKit

// Each rectangle is expressed in twelfths, from the top left.
struct Tile: Codable, Equatable {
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
struct Binding: Codable, Equatable {
  var name, key: String
  var mods: UInt32
  var enabled: Bool
  var tile: Tile?
  var code: UInt32 { codes[key]! }
  var flags: UInt32 {
    [controlKey, optionKey, shiftKey, cmdKey].enumerated().reduce(UInt32(0)) {
      $0 | (mods & (1 << $1.offset) != 0 ? UInt32($1.element) : 0)
    }
  }
  var label: String {
    ["⌃", "⌥", "⇧", "⌘"].enumerated().filter { mods & (1 << $0.offset) != 0 }.map { $0.element }
      .joined() + key
  }
}
let codes = Dictionary(
  uniqueKeysWithValues: zip(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".map(String.init) + [
      "Space", "Return", "Left", "Right", "Up", "Down",
    ],
    [
      0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6,
      29, 18, 19, 20, 21, 23, 22, 26, 28, 25, 49, 36, 123, 124, 126, 125,
    ].map(UInt32.init)))
typealias Preset = (code: UInt32, key: String, name: String, tile: Tile?)
let presets: [Preset] = [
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
let defaults = presets.map {
  Binding(name: $0.name, key: $0.key, mods: 5, enabled: true, tile: $0.tile)
}
func valid(_ rows: [Binding]) -> Bool {
  guard (1...200).contains(rows.count), rows[0].tile == nil else { return false }
  var seen = Set<String>()
  for (i, r) in rows.enumerated() {
    guard codes[r.key] != nil, r.mods < 16, r.mods & 11 != 0,
      !r.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, r.name.count <= 50,
      !r.enabled || seen.insert(r.label).inserted
    else { return false }
    if i > 0 {
      guard let t = r.tile, (0..<12).contains(t.x), (0..<12).contains(t.y),
        (1...12 - t.x).contains(t.width), (1...12 - t.y).contains(t.height)
      else { return false }
    }
  }
  return true
}
var bindings = defaults
let editingTest = CommandLine.arguments.contains("--editor-test")
let smokeTest = CommandLine.arguments.contains("--smoke")
let preferences =
  editingTest || smokeTest
  ? UserDefaults(suiteName: "io.github.huang47.PaneGrid.test.\(getpid())")! : UserDefaults.standard
struct Settings: Codable, Equatable {
  var rows: [Binding]
  var animate: Bool
  enum CodingKeys: String, CodingKey {
    case rows = "PaneGridShortcuts"
    case animate = "AnimateWindowMoves"
  }
}

struct SettingsFile {
  let url: URL
  private(set) var snapshot: Data?
  enum Failure: Error { case invalid, changed }

  func read() throws -> Data? {
    do { return try Data(contentsOf: url) }
    catch CocoaError.fileReadNoSuchFile {
      // Never replace a dangling symlink with a new regular file.
      if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
        throw Failure.changed
      }
      return nil
    }
  }

  mutating func changes() throws -> Settings? {
    guard let data = try read(), data != snapshot else { return nil }
    let settings = try JSONDecoder().decode(Settings.self, from: data)
    guard valid(settings.rows) else { throw Failure.invalid }
    snapshot = data
    return settings
  }

  mutating func save(_ settings: Settings) throws {
    guard valid(settings.rows) else { throw Failure.invalid }
    guard try read() == snapshot else { throw Failure.changed }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(settings) + Data([10])
    let target = url.resolvingSymlinksInPath()
    try FileManager.default.createDirectory(
      at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: target, options: .atomic)
    snapshot = data
  }
}

let configRoot = editingTest || smokeTest
  ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/panegrid")
var configFile = SettingsFile(url: configRoot.appendingPathComponent("settings.json"))
var animateMoves = false

func testSettings() throws {
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? fm.removeItem(at: root) }
  let target = root.appendingPathComponent("repo/settings.json")
  let link = root.appendingPathComponent("settings.json")
  var repo = SettingsFile(url: target)
  let original = Settings(rows: defaults, animate: false)
  try repo.save(original)
  try fm.createSymbolicLink(at: link, withDestinationURL: target)
  var file = SettingsFile(url: link)
  let loaded = try file.changes()
  precondition(loaded == original)
  let edited = Settings(rows: Array(defaults.prefix(2)), animate: true)
  try file.save(edited)
  precondition(link.resolvingSymlinksInPath() == target.resolvingSymlinksInPath())
  let saved = try repo.changes()
  precondition(saved == edited)
  try repo.save(original)
  do { try file.save(edited); fatalError("Stale save") } catch SettingsFile.Failure.changed {}
  let pulled = try file.changes()
  precondition(pulled == original)
  let bad = try JSONEncoder().encode(Settings(rows: [], animate: true))
  try bad.write(to: target, options: .atomic)
  do { _ = try file.changes(); fatalError("Invalid rows") } catch SettingsFile.Failure.invalid {}
  precondition(file.snapshot == repo.snapshot)
  try fm.removeItem(at: target)
  var dangling = SettingsFile(url: link)
  do { try dangling.save(original); fatalError("Replaced link") } catch SettingsFile.Failure.changed {}
  print("Settings symlink, reload, conflict and validation passed")
}
if CommandLine.arguments.contains("--check-settings") {
  do {
    guard let settings = try configFile.changes() else { throw SettingsFile.Failure.invalid }
    print(configFile.url.resolvingSymlinksInPath().path, settings.rows.count, "shortcuts, animation:", settings.animate)
    exit(0)
  } catch {
    print("Cannot read settings:", error)
    exit(1)
  }
}
if CommandLine.arguments.contains("--defaults") {
  print(String(decoding: try! JSONEncoder().encode(defaults), as: UTF8.self))
  exit(0)
}
func placementArea(
  frame: CGRect, visible: CGRect, autoHide: Bool, orientation: String?, stageManager: Bool
) -> CGRect {
  guard visible.minX > frame.minX, autoHide, orientation == "left", !stageManager else {
    return visible
  }
  return CGRect(
    x: frame.minX, y: visible.minY, width: visible.maxX - frame.minX, height: visible.height)
}

extension NSScreen {
  var tilingArea: CGRect {
    let visible = visibleFrame
    guard visible.minX > frame.minX else { return visible }
    let dock = "com.apple.dock" as CFString
    let manager = "com.apple.WindowManager" as CFString
    return placementArea(
      frame: frame, visible: visible,
      autoHide: CFPreferencesCopyAppValue("autohide" as CFString, dock) as? Bool ?? false,
      orientation: CFPreferencesCopyAppValue("orientation" as CFString, dock) as? String,
      stageManager: CFPreferencesCopyAppValue("GloballyEnabled" as CFString, manager) as? Bool ?? false)
  }
}

if CommandLine.arguments.contains("--test") {
  try testSettings()
  let display = CGRect(x: 0, y: 0, width: 5120, height: 1440)
  let inset = CGRect(x: 48, y: 0, width: 5072, height: 1410)
  func area(_ autoHide: Bool, _ edge: String?, stageManager: Bool = false) -> CGRect {
    placementArea(
      frame: display, visible: inset, autoHide: autoHide, orientation: edge,
      stageManager: stageManager)
  }
  let restored = area(true, "left")
  precondition(Tile(0, 0, 3, 12).frame(restored) == CGRect(x: 0, y: 0, width: 1280, height: 1410))
  precondition(Tile(9, 0, 3, 12).frame(restored).minX == 3840)
  precondition(area(false, "left") == inset)
  precondition(area(true, "right") == inset)
  precondition(area(true, nil) == inset)
  precondition(area(true, "left", stageManager: true) == inset)
  let secondary = CGRect(x: -1920, y: 100, width: 1920, height: 1080)
  let usable = CGRect(x: -1920, y: 140, width: 1900, height: 1010)
  precondition(
    placementArea(
      frame: secondary, visible: CGRect(x: -1872, y: 140, width: 1852, height: 1010),
      autoHide: true, orientation: "left", stageManager: false) == usable)
  precondition(valid(defaults) && !valid(defaults + [defaults[1]]))
  precondition(defaults.map { $0.code } == presets.map { $0.code })
  precondition(defaults[0].flags == UInt32(controlKey | shiftKey))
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
func suspendAnimation(_ window: AXUIElement) -> AXUIElement? {
  var pid: pid_t = 0
  guard AXUIElementGetPid(window, &pid) == .success else { return nil }
  let owner = AXUIElementCreateApplication(pid)
  let key = "AXEnhancedUserInterface"
  guard attr(owner, key) as? Bool == true else { return nil }
  // AppKit can apply this write while returning .notImplemented. Always restore it.
  AXUIElementSetAttributeValue(owner, key as CFString, kCFBooleanFalse)
  return owner
}
// Some apps animate AX changes. A position write during a resize can cancel it.
func updateFrame(_ window: AXUIElement, _ target: CGRect, from frame: CGRect, moveFirst: Bool) {
  // AppKit may animate AX writes when enhanced accessibility is active.
  // Restore the app's setting before returning, including between retries.
  let suspended = animateMoves ? nil : suspendAnimation(window)
  defer {
    if let suspended {
      AXUIElementSetAttributeValue(suspended, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }
  }
  var p = target.origin
  var size = target.size
  func move() {
    AXUIElementSetAttributeValue(
      window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
  }
  func resize() {
    AXUIElementSetAttributeValue(
      window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
  }
  if frame.size == size {
    if frame.origin != p { move() }
    return
  }
  if moveFirst && frame.origin != p {
    move()
    if bounds(window)?.origin == p { resize() }
  } else {
    resize()
    if let current = bounds(window), current.size == size && current.origin != p { move() }
  }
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
class Manager: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate,
  WKScriptMessageHandler
{
  var editor: NSWindow?
  var paused = false
  func reloadSettings() {
    guard editor == nil, let settings = try? configFile.changes() else { return }
    bindings = settings.rows
    animateMoves = settings.animate
    last = nil
    refresh()
  }
  @objc func configure() {
    reloadSettings()
    dismiss()
    if editor == nil {
      let config = WKWebViewConfiguration()
      config.userContentController.add(self, name: "editor")
      let view = WKWebView(frame: .zero, configuration: config)
      view.navigationDelegate = self
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 860, height: 604),
        styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
        defer: false)
      window.contentMinSize = NSSize(width: 800, height: 530)
      window.title = "PaneGrid · Settings"
      window.contentView = view
      window.isReleasedWhenClosed = false
      window.delegate = self
      window.center()
      editor = window
      let url = Bundle.main.url(forResource: "Editor", withExtension: "html")!
      view.loadFileURL(url, allowingReadAccessTo: url)
    }
    app.activate(ignoringOtherApps: true)
    editor?.makeKeyAndOrderFront(nil)
  }
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    let resource = Bundle.main.url(forResource: "Editor", withExtension: "html")
    decisionHandler(
      action.request.url?.standardizedFileURL == resource?.standardizedFileURL ? .allow : .cancel)
  }
  func windowWillClose(_ notification: Notification) {
    if paused { refresh() }
    (editor?.contentView as? WKWebView)?.configuration.userContentController
      .removeScriptMessageHandler(forName: "editor")
    editor = nil
    reloadSettings()
  }
  func windowDidResignKey(_ notification: Notification) { if paused { refresh() } }
  struct Request: Decodable {
    let action: String
    let rows: [Binding]?
    let animate: Bool?
  }
  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage
  ) {
    guard message.frameInfo.isMainFrame, let view = message.webView, view === editor?.contentView,
      let raw = message.body as? String,
      let request = try? JSONDecoder().decode(Request.self, from: Data(raw.utf8))
    else { return }
    switch request.action {
    case "ready":
      func json(_ rows: [Binding]) -> String {
        String(decoding: try! JSONEncoder().encode(rows), as: UTF8.self)
      }
      let animate = animateMoves
      view.evaluateJavaScript("loadEditor(\(json(bindings)),\(json(defaults)),true,\(animate))")
      if editingTest {
        view.evaluateJavaScript(
          """
            const animation = document.querySelector('#animate')
            if (animation.checked || animation.parentElement.hidden) throw Error('Animation default')
            animation.click()
            if (document.querySelector('#save').disabled) throw Error('Animation change')
            document.querySelector('#add').click()
            document.querySelector('#name').value='Reading'
            document.querySelector('#name').dispatchEvent(new Event('input'))
            document.querySelector('#save').click()
          """
        ) { _, error in
          if let error {
            print(error)
            exit(5)
          }
        }
      }
    case "pause":
      paused = true
      for ref in refs.values { UnregisterEventHotKey(ref) }
      refs.removeAll()
    case "resume": refresh()
    case "save":
      guard let rows = request.rows, valid(rows) else {
        view.evaluateJavaScript("saved('Check shortcut names and keys.')")
        return
      }
      let old = bindings
      let unavailable = Set(
        old.indices.filter { refs[$0] == nil && old[$0].enabled }.map { old[$0].label })
      bindings = rows
      last = nil
      refresh()
      if trusted,
        let i = rows.indices.first(where: {
          rows[$0].enabled && refs[$0] == nil && !unavailable.contains(rows[$0].label)
        })
      {
        bindings = old
        refresh()
        view.evaluateJavaScript("saved('" + rows[i].label + " is in use by another app.')")
      } else {
        let settings = Settings(rows: rows, animate: request.animate ?? animateMoves)
        do {
          try configFile.save(settings)
        } catch {
          bindings = old
          refresh()
          if case SettingsFile.Failure.changed = error {
            view.evaluateJavaScript("saved('Settings changed on disk. Close and reopen Settings.')")
          } else {
            view.evaluateJavaScript("saved('Could not write settings.json. Check file permissions.')")
          }
          return
        }
        animateMoves = settings.animate
        view.evaluateJavaScript("saved('')")
        if editingTest {
          var reader = SettingsFile(url: configFile.url)
          let result = try! reader.changes()!
          precondition(result.animate)
          let persisted = result.rows
          try? FileManager.default.removeItem(at: configRoot)
          precondition(
            persisted == bindings && persisted.count == 22 && persisted.last?.name == "Reading")
          preferences.removePersistentDomain(forName: "io.github.huang47.PaneGrid.test.\(getpid())")
          print("Editor added and persisted Reading")
          exit(0)
        }
      }
    default: break
    }
  }
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  var refs = [Int: EventHotKeyRef]()
  var panels = [NSPanel]()
  var preview: NSPanel?
  var last: (AXUIElement, Int, CGRect)?
  var trusted = false
  var monitor: Any?
  func applicationDidFinishLaunching(_ notification: Notification) {
    if editingTest {
      configure()
      DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
        print("Editor timed out")
        exit(4)
      }
      return
    }
    if smokeTest {
      refresh()
      guard let menu = status.menu,
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
        menu.items.first?.title == "PaneGrid \(version)",
        status.button?.toolTip?.hasPrefix("PaneGrid \(version) · ") == true,
        menu.item(withTitle: "Settings…") != nil,
        menu.item(withTitle: "Animate Window Moves") == nil,
        !animateMoves
      else {
        print("Unexpected menu version, tooltip or animation settings")
        exit(8)
      }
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
        let target = Tile(0, 0, 6, 12).frame(flip(NSScreen.screens[0].tilingArea))
        if CommandLine.arguments.contains("--delayed") {
          // Simulate a client finishing a resize with a stale origin.
          let start = bounds(w)!
          let expected = Tile(6, 0, 6, 12).frame(flip(NSScreen.screens[0].tilingArea))
          self.placeShortcut(w, 2, expected)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) {
            var stale = expected
            stale.origin = start.origin
            test.setFrame(flip(stale), display: true)
          }
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let actual = bounds(w)
            print("One press", actual as Any, "expected", expected)
            guard actual == expected, self.last?.2 == expected else { exit(6) }
            // An older verification must never move a window back after a new shortcut.
            self.placeShortcut(w, 1, target)
            self.placeShortcut(w, 2, expected)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.40) {
              guard bounds(w) == expected, self.last?.1 == 2 else { exit(7) }
              print("Latest shortcut wins")
              exit(0)
            }
          }
          return
        }
        let enhanced = "AXEnhancedUserInterface"
        AXUIElementSetAttributeValue(own, enhanced as CFString, kCFBooleanTrue)
        guard attr(own, enhanced) as? Bool == true else { exit(10) }
        self.placeShortcut(w, nil, target)
        guard attr(own, enhanced) as? Bool == true else { exit(11) }
        let ok = bounds(w) == target
        print("AX resize", ok, "actual", bounds(w) as Any, "expected", target)
        self.show(w)
        let grid = self.panels[0].contentView!.subviews.compactMap { $0 as? Grid }.first!
        grid.anchor = 35
        grid.tip = 3
        let right = Tile(6, 0, 6, 12).frame(flip(NSScreen.screens[0].tilingArea))
        grid.select!(grid.tile!, false)
        grid.select!(grid.tile!, true)
        print("Grid resize", bounds(w) == right)
        let gridOK = bounds(w) == right
        exit(ok && gridOK ? 0 : 3)
      }
      return
    }
    animateMoves = preferences.bool(forKey: "AnimateWindowMoves")
    if let data = preferences.data(forKey: "PaneGridShortcuts"),
      let rows = try? JSONDecoder().decode([Binding].self, from: data), valid(rows)
    {
      bindings = rows
    }
    do {
      if let settings = try configFile.changes() {
        bindings = settings.rows
        animateMoves = settings.animate
      } else {
        try configFile.save(Settings(rows: bindings, animate: animateMoves))
      }
    } catch {
      NSLog("Cannot load PaneGrid settings: %@", error.localizedDescription)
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
    if CommandLine.arguments.contains("--settings") { configure() }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
      self.reloadSettings()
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
    placementID += 1
    paused = false
    dismiss()
    for ref in refs.values { UnregisterEventHotKey(ref) }
    refs.removeAll()
    trusted = !editingTest && !smokeTest && AXIsProcessTrusted()
    let menu = NSMenu()
    func item(_ title: String, _ action: Selector? = nil) -> NSMenuItem {
      let m = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      m.target = self
      return m
    }
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    let name = version.map { "PaneGrid \($0)" } ?? "PaneGrid"
    menu.addItem(.sectionHeader(title: name))
    _ = item("Settings…", #selector(configure))
    menu.addItem(.separator())
    if !trusted {
      _ = item("Allow Accessibility…", #selector(permission))
    } else {
      for (i, b) in bindings.enumerated() {
        guard b.enabled else { continue }
        register(b.code, b.flags, i)
        let label = refs[i] == nil ? "Unavailable · " : ""
        let m = item("\(b.name)     \(label)\(b.label)", #selector(pick(_:)))
        m.tag = i
        if i == 0 { menu.addItem(.separator()) }
      }
      menu.addItem(.separator())
      _ = item("Retry shortcuts", #selector(refresh))
    }
    let total = bindings.filter { $0.enabled }.count
    status.button?.title = refs.count == total ? "" : " !"
    status.button?.toolTip = "\(name) · \(refs.count)/\(total) shortcuts"
    _ = item("Quit PaneGrid", #selector(quit))
    status.menu = menu
    preferences.set(
      "trusted=\(trusted) registered=\(refs.count)", forKey: "PaneGridStatus")
  }
  @objc func quit() { app.terminate(nil) }
  @objc func pick(_ sender: NSMenuItem) { DispatchQueue.main.async { self.run(sender.tag) } }
  func dismiss() {
    if let ref = refs.removeValue(forKey: 9999) { UnregisterEventHotKey(ref) }
    if let m = monitor {
      NSEvent.removeMonitor(m)
      monitor = nil
    }
    panels.forEach { $0.orderOut(nil) }
    panels = []
    preview?.orderOut(nil)
    preview = nil
  }
  // Only the most recent placement may correct a late frame or enable cycling.
  private var placementID = 0
  func placeShortcut(_ window: AXUIElement, _ key: Int?, _ target: CGRect) {
    placementID += 1
    let id = placementID
    last = nil
    let maxAttempts = 6
    let clickCount = CGEventSource.counterForEventType(
      .combinedSessionState, eventType: .leftMouseDown)
    func check(_ step: Int) {
      guard id == placementID, let frame = bounds(window) else { return }
      if step > 0 {
        guard NSEvent.pressedMouseButtons == 0,
          CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
            == clickCount
        else { return }
      }
      if frame == target {
        if let key { last = (window, key, target) }
        if step > 0 { return }
      } else {
        last = nil
        guard step < maxAttempts else { return }
        // Allow each AX animation to settle. Alternate the order when the
        // screen edge constrains growth or the app enforces a minimum size.
        let growing = target.width > frame.width || target.height > frame.height
        updateFrame(
          window, target, from: frame, moveFirst: step == 0 ? growing : step.isMultiple(of: 2))
        if let key, bounds(window) == target { last = (window, key, target) }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { check(step + 1) }
    }
    check(0)
  }
  func run(_ i: Int) {
    if paused { return }
    placementID += 1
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
      let target = tile.frame(flip(screens[j].tilingArea))
      placeShortcut(w, i, target)
    } else {
      last = nil
      show(w)
    }
  }
  func show(_ window: AXUIElement) {
    register(53, 0, 9999)
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
      self.dismiss()
    }
    let shade = makePanel(.zero)
    shade.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
    shade.ignoresMouseEvents = true
    shade.backgroundColor = NSColor.systemTeal.withAlphaComponent(0.28)
    preview = shade
    for screen in NSScreen.screens {
      let area = screen.tilingArea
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
          self?.placeShortcut(window, nil, target)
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
