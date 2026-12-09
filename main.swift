import Carbon
import Cocoa

final class Canvas: NSView {
  var strokes: [NSBezierPath] = []
  var current: NSBezierPath?
  var start = NSPoint.zero
  enum Tool { case pen, arrow, rect }
  static var tool = Tool.pen
  var activeTool = Tool.pen
  var dragged = false

  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
  }

  override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
  override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.systemRed.setStroke()
    strokes.forEach { $0.stroke() }
    current?.stroke()
  }

  func newPath(at point: NSPoint) -> NSBezierPath {
    let path = NSBezierPath()
    path.lineWidth = CGFloat(UserDefaults.standard.object(forKey: "thickness") as? Double ?? 4)
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.move(to: point)
    return path
  }

  func arrow(to end: NSPoint) -> NSBezierPath {
    let path = newPath(at: start)
    path.line(to: end)
    let angle = atan2(end.y - start.y, end.x - start.x)
    for spread in [0.5, -0.5] {
      path.move(to: end)
      path.line(to: NSPoint(x: end.x - 20 * cos(angle + spread), y: end.y - 20 * sin(angle + spread)))
    }
    return path
  }

  func rectangle(to end: NSPoint) -> NSBezierPath {
    let path = newPath(at: start)
    path.appendRect(NSRect(x: min(start.x, end.x), y: min(start.y, end.y),
                           width: abs(end.x - start.x), height: abs(end.y - start.y)))
    return path
  }

  override func mouseDown(with event: NSEvent) {
    start = convert(event.locationInWindow, from: nil)
    activeTool = Canvas.tool
    dragged = false
    current = newPath(at: start)
  }

  override func mouseDragged(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    dragged = true
    switch activeTool {
    case .arrow: current = arrow(to: point)
    case .rect: current = rectangle(to: point)
    case .pen: current?.line(to: point)
    }
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    if dragged, let path = current { strokes.append(path) }
    current = nil
    needsDisplay = true
  }

  override func keyDown(with event: NSEvent) {
    let key = event.charactersIgnoringModifiers
    if event.keyCode == UInt16(kVK_Escape) {
      (NSApp.delegate as! AppDelegate).setDrawing(false)
    } else if key == "z" && event.modifierFlags.contains(.command) {
      _ = strokes.popLast()
      needsDisplay = true
    } else if key == "p" {
      Canvas.tool = .pen
    } else if key == "a" {
      Canvas.tool = .arrow
    } else if key == "r" {
      Canvas.tool = .rect
    } else if let key, let index = ["1", "2", "3", "4"].firstIndex(of: key) {
      let delegate = NSApp.delegate as! AppDelegate
      delegate.pickThickness(delegate.thicknessItems[index])
    } else if key == "c" || key == "e" {
      strokes.removeAll()
      needsDisplay = true
    }
  }
}

final class Overlay: NSWindow {
  override var canBecomeKey: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  var windows: [Overlay] = []
  var statusItem: NSStatusItem!
  var hotKey: EventHotKeyRef?
  var thicknessItems: [NSMenuItem] = []

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="366 34.5 61 57.5"><path d="M382.8,57.7l-14.7,32.5h13.9l.8-1.8c3.1-7.4,6.2-14.7,9.3-22.1l5.3-12.7,7.8,18.8h-10.8l-4.3,10.2h19.3l3.1,7.6h14.1l-24.2-53.9h-10l-9.7,21.4h.1Z"/></svg>"#
    let icon = NSImage(data: Data(svg.utf8))!
    icon.size = NSSize(width: 61.0 / 57.5 * 13, height: 13)
    icon.isTemplate = true
    icon.accessibilityDescription = "Screen Annotate"
    statusItem.button?.image = icon
    let menu = NSMenu()
    menu.autoenablesItems = false
    let header = NSMenuItem(title: "Screen Annotate", action: nil, keyEquivalent: "")
    header.isEnabled = false
    menu.addItem(header)
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Draw  (Ctrl+Option+D)", action: #selector(toggle), keyEquivalent: ""))
    menu.addItem(.separator())
    let thicknessHeader = NSMenuItem(title: "Thickness", action: nil, keyEquivalent: "")
    thicknessHeader.isEnabled = false
    menu.addItem(thicknessHeader)
    for (number, (name, width)) in [("Thin", 2), ("Medium", 4), ("Thick", 8), ("Extra thick", 14)].enumerated() {
      let item = NSMenuItem(title: "\(name)  (\(number + 1))", action: #selector(pickThickness(_:)), keyEquivalent: "")
      item.tag = width
      item.indentationLevel = 1
      menu.addItem(item)
      thicknessItems.append(item)
    }
    markThickness()
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    statusItem.menu = menu

    let id = EventHotKeyID(signature: OSType(0x5350_454E), id: 1)
    RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(controlKey | optionKey), id,
                        GetApplicationEventTarget(), 0, &hotKey)
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
      DispatchQueue.main.async { (NSApp.delegate as! AppDelegate).toggle() }
      return noErr
    }, 1, &spec, nil, nil)
  }

  @objc func toggle() { setDrawing(windows.isEmpty) }

  @objc func pickThickness(_ sender: NSMenuItem) {
    UserDefaults.standard.set(Double(sender.tag), forKey: "thickness")
    markThickness()
  }

  func markThickness() {
    let width = Int(UserDefaults.standard.object(forKey: "thickness") as? Double ?? 4)
    thicknessItems.forEach { $0.state = $0.tag == width ? .on : .off }
  }

  func setDrawing(_ on: Bool) {
    windows.forEach { $0.orderOut(nil) }
    windows.removeAll()
    guard on else {
      NSApp.hide(nil)
      return
    }

    for screen in NSScreen.screens {
      let window = Overlay(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.isOpaque = false
      window.backgroundColor = NSColor(white: 0, alpha: 0.01)
      window.hasShadow = false
      window.ignoresMouseEvents = false
      window.level = .screenSaver
      window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
      window.contentView = Canvas(frame: NSRect(origin: .zero, size: screen.frame.size))
      window.orderFrontRegardless()
      windows.append(window)
    }

    NSApp.activate(ignoringOtherApps: true)
    let mouse = NSEvent.mouseLocation
    let target = windows.first { $0.frame.contains(mouse) } ?? windows[0]
    target.makeKey()
    target.makeFirstResponder(target.contentView)
    NSCursor.crosshair.set()
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
