import AppKit
import ApplicationServices
import QuartzCore
import OSLog

private func tr(_ key: String, _ args: CVarArg...) -> String {
  String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
}

struct WindowKey: Hashable {
  let pid: pid_t
  let number: UInt32
}
typealias Frames = [WindowKey: CGRect]

// A partially swiped desktop only has the strip. No app geometry is
// requested while waiting for the committed state.
@MainActor final class Reader {
  private var manager: NSRunningApplication?
  private var previousIDs = Set<UInt32>()
  private var markers = [UInt32: Int]()
  private var pending = Set<UInt32>()
  private var wm: pid_t = -1
  var activeIDs = Set<UInt32>()
  private var owners = [UInt32: pid_t]()
  private var root: AXUIElement?
  var strip: UInt32? { markers.filter { $0.value == 14 }.keys.min() }
  func displays() -> [AXUIElement] {
    guard let root else { return [] }
    return AX.children(root).filter { AX.string($0, kAXIdentifierAttribute) == "mc.display" }
  }
  func targets(_ displays: [AXUIElement]) -> Frames {
    var windows = [String: [WindowKey]]()
    for (number, pid) in owners {
      guard let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier else {
        continue
      }
      windows[id, default: []].append(WindowKey(pid: pid, number: number))
    }
    var candidates = [String: [CGRect]]()
    for display in displays {
      for item in AX.children(display) {
        guard let key = AX.string(item, kAXIdentifierAttribute),
          let suffix = key.range(of: ".space.", options: .backwards),
          AX.string(item, kAXRoleAttribute) == "AXButton",
          let f = AX.frame(item), f.width > 24, f.height > 24
        else { continue }
        candidates[String(key[..<suffix.lowerBound]), default: []].append(f)
      }
    }
    var frames = Frames()
    for (id, rects) in candidates {
      guard let keys = windows[id], rects.count <= keys.count else { continue }
      for (key, rect) in zip(keys.sorted { $0.number < $1.number }, rects) { frames[key] = rect }
    }
    return frames
  }
  func committed() -> UInt32? {
    if manager?.isTerminated != false {
      manager =
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.WindowManager")
        .first
      wm = manager?.processIdentifier ?? -1
      root = manager.map { AXUIElementCreateApplication($0.processIdentifier) }
      if let root { AXUIElementSetMessagingTimeout(root, 0.035) }
      owners.removeAll()
      previousIDs.removeAll()
      markers.removeAll()
    }
    let ids = Set(VisibleIDs().map(\.uint32Value))
    if ids != previousIDs || !pending.isEmpty {
      owners = owners.filter { ids.contains($0.key) }
      markers = markers.filter { ids.contains($0.key) }
      let additions = ids.subtracting(previousIDs).union(pending.intersection(ids))
      pending.removeAll(keepingCapacity: true)
      for id in additions {
        guard
          let r = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [NSDictionary])?.first
        else {
          pending.insert(id)
          continue
        }
        if r[kCGWindowOwnerPID] as? Int32 == wm, let layer = r[kCGWindowLayer] as? Int {
          markers[id] = layer
        } else if r[kCGWindowLayer] as? Int == 0, let pid = r[kCGWindowOwnerPID] as? Int32,
          pid != getpid()
        {
          owners[id] = pid
        }
      }
      previousIDs = ids
    }
    activeIDs = ids
    guard markers.values.contains(14) else { return nil }
    return markers.filter { $0.value == 19 }.keys.min()
  }
  func snapshot() -> Frames {
    let records =
      CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
      as? [NSDictionary] ?? []
    var result = Frames()
    for r in records {
      guard let pid = r[kCGWindowOwnerPID] as? Int32, pid != getpid(), pid != wm,
        r[kCGWindowLayer] as? Int == 0, let number = r[kCGWindowNumber] as? UInt32,
        let b = r[kCGWindowBounds] as? NSDictionary, let f = CGRect(dictionaryRepresentation: b),
        f.width > 24, f.height > 24, (r[kCGWindowAlpha] as? Double ?? 1) > 0
      else { continue }
      result[WindowKey(pid: pid, number: number)] = f
    }
    return result
  }
}
struct Gate {
  var session: UInt32?
  var deadline = 0.0
  var candidate = Frames()
  var presented = false
  var attempts = 0
  mutating func reset(_ id: UInt32?, at t: Double) {
    session = id
    deadline = t + 0.180
    candidate = [:]
    presented = false
    attempts = 0
  }
  mutating func ready(_ now: Double, read: () -> Frames) -> Frames? {
    guard session != nil, !presented, now >= deadline else { return nil }
    let latest = read()
    attempts += 1
    let stable =
      !latest.isEmpty && latest.count == candidate.count
      && latest.allSatisfy { key, f in
        guard let prior = candidate[key] else { return false }
        return abs(prior.minX - f.minX) <= 2 && abs(prior.minY - f.minY) <= 2
          && abs(prior.width - f.width) <= 2 && abs(prior.height - f.height) <= 2
      }
    if stable {
      presented = true
      return latest
    }
    candidate = latest
    deadline = now + (attempts < 10 ? 0.030 : 0.22)
    return nil
  }
}
func logo(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ ink: NSColor) {
  NSGraphicsContext.saveGraphicsState()
  let t = NSAffineTransform()
  t.translateX(by: x - size / 2, yBy: y - size / 2)
  t.scale(by: size / 20)
  t.concat()
  let p = NSBezierPath()
  p.lineWidth = 1.75
  p.lineCapStyle = .round
  p.move(to: .init(x: 7.25, y: 15.75))
  p.line(to: .init(x: 16, y: 15.75))
  p.curve(
    to: .init(x: 18.5, y: 13.25), controlPoint1: .init(x: 17.6, y: 15.75),
    controlPoint2: .init(x: 18.5, y: 14.85))
  p.line(to: .init(x: 18.5, y: 6.25))
  p.curve(
    to: .init(x: 16, y: 3.75), controlPoint1: .init(x: 18.5, y: 4.65),
    controlPoint2: .init(x: 17.6, y: 3.75))
  p.line(to: .init(x: 4, y: 3.75))
  p.curve(
    to: .init(x: 1.5, y: 6.25), controlPoint1: .init(x: 2.4, y: 3.75),
    controlPoint2: .init(x: 1.5, y: 4.65))
  p.line(to: .init(x: 1.5, y: 10.9))
  ink.setStroke()
  p.stroke()
  ink.setFill()
  NSBezierPath(ovalIn: NSRect(x: 0.35, y: 13.05, width: 4.55, height: 4.55)).fill()
  NSGraphicsContext.restoreGraphicsState()
}

@MainActor func menuIcon() -> NSImage {
  let icon = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in
    logo(10, 10, 20, .black)
    return true
  }
  icon.isTemplate = true
  icon.accessibilityDescription = "WindowBadge"
  return icon
}

@MainActor func artwork(_ icon: NSImage, side: CGFloat) -> CGImage? {
  let w = side + 20
  guard
    let bmp = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(w) * 2, pixelsHigh: Int(w) * 2, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)
  else { return nil }
  bmp.size = CGSize(width: w, height: w)
  guard let ctx = NSGraphicsContext(bitmapImageRep: bmp) else { return nil }
  NSGraphicsContext.saveGraphicsState()
  defer { NSGraphicsContext.restoreGraphicsState() }
  NSGraphicsContext.current = ctx
  let g = ctx.cgContext
  let bounds = CGRect(x: 10, y: 10, width: side, height: side)
  let face = bounds.insetBy(dx: side * 0.1 - 2, dy: side * 0.1 - 2)
  let edge = face.insetBy(dx: -0.75, dy: -0.75)
  let radius = side * 0.19 + 1.5
  g.saveGState()
  g.setShadow(
    offset: CGSize(width: 0, height: -2), blur: 5,
    color: NSColor.black.withAlphaComponent(0.30).cgColor)
  NSColor(white: 0.72, alpha: 1).setFill()
  NSBezierPath(roundedRect: edge, xRadius: radius + 0.75, yRadius: radius + 0.75).fill()
  g.restoreGState()
  NSColor.white.setFill()
  NSBezierPath(roundedRect: face, xRadius: radius, yRadius: radius).fill()
  icon.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
  return bmp.cgImage
}

@MainActor final class Canvas: NSPanel {
  let plane = CALayer()
  init(frame: CGRect) {
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    ignoresMouseEvents = true
    isReleasedWhenClosed = false
    animationBehavior = .none
    collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    level = .init(rawValue: Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
    let root = NSView(frame: CGRect(origin: .zero, size: frame.size))
    plane.frame = root.bounds
    plane.backgroundColor = NSColor.clear.cgColor
    root.layer = plane
    root.wantsLayer = true
    contentView = root
    setFrame(frame, display: false, animate: false)
  }
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

struct Reentry {
  var blocked = false
  var sawAbsence = false
  var previous: UInt32?
  mutating func escape(_ id: UInt32?) {
    blocked = true
    sawAbsence = false
    previous = id
  }
  mutating func allows(_ id: UInt32?, hasAX: Bool) -> Bool {
    if !blocked { return true }
    if !hasAX && id == nil { sawAbsence = true }
    if hasAX && (sawAbsence || (id != nil && previous != nil && id != previous)) {
      self = Reentry()
      return true
    }
    return false
  }
}
@MainActor final class Badge {
  let sprite = CALayer()
  init(_ image: CGImage, side: CGFloat) {
    sprite.contentsScale = 2
    sprite.contents = image
    sprite.bounds = CGRect(x: 0, y: 0, width: side + 20, height: side + 20)
    let inset = 10 / (side + 20)
    sprite.anchorPoint = CGPoint(x: inset, y: 1 - inset)
    sprite.actions = [
      "position": NSNull(), "transform": NSNull(), "contents": NSNull(), "onOrderIn": NSNull(),
      "onOrderOut": NSNull(),
    ]
  }
  var animations = [String: CABasicAnimation]()
  func prepare(
    _ f: CGRect, top: CGFloat, scale: CGFloat, canvas: Canvas, reduce: Bool, origin: CGRect?
  ) {
    let end = CGPoint(x: f.minX + 4 - canvas.frame.minX, y: top - f.minY - 4 - canvas.frame.minY)
    sprite.position = end
    sprite.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    canvas.plane.addSublayer(sprite)
    guard !reduce else { return }
    let dx = (origin?.minX ?? f.minX) - f.minX
    let dy = f.minY - (origin?.minY ?? f.minY)
    // Use the final section only. The desktop has already moved at commit.
    let fraction = min(0.38, 180 / max(1, hypot(dx, dy)))
    let start = CGPoint(x: end.x + dx * fraction, y: end.y + dy * fraction)
    let duration = 0.220
    let slide = CABasicAnimation(keyPath: "position")
    slide.fromValue = NSValue(point: start)
    slide.toValue = NSValue(point: end)
    slide.duration = duration
    let grow = CABasicAnimation(keyPath: "transform.scale")
    grow.fromValue = scale * 0.8
    grow.toValue = scale
    grow.duration = duration
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0.65
    fade.toValue = 1.0
    fade.duration = 0.065
    let curve = CAMediaTimingFunction(controlPoints: 0.19, 0.59, 0.26, 1)
    slide.timingFunction = curve
    grow.timingFunction = curve
    animations = ["arrival": slide, "grow": grow, "fade": fade]
  }
  func play(remaining: Double) {
    if remaining >= 0.040 {
      for (key, animation) in animations {
        animation.duration = min(animation.duration, remaining)
        sprite.add(animation, forKey: key)
      }
    }
    animations.removeAll()
  }
}
@MainActor final class Agent: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let log = Logger(subsystem: "io.github.GundamLeee.WindowBadge", category: "Recovery")
  var reader = Reader()
  private var missedChecks = 0
  private var rebuiltThisEntry = false
  var status: NSStatusItem!
  var enabled = true
  var surfaces = [Canvas]()
  var shown = [WindowKey: Badge]()
  var icons = [pid_t: CGImage]()
  var gate = Gate()
  var stripID: UInt32?
  var trusted = false
  var checkedTrust = -Double.infinity
  var reentry = Reentry()
  var escaped: Bool { reentry.blocked }
  var origins = Frames()
  var nextOrigin = 0.0
  var missingSince: Double?
  var checkPanelAt = 0.0
  var visible = false
  var axSeen = false
  var monitor: Any?
  var lastRead = -Double.infinity
  var prepared = Frames()
  var checkAt = 0.0
  var entryReport = ""
  var confirmedAt = 0.0
  var method = tr("waiting")
  var size =
    [32, 40, 48, 56].first { $0 == UserDefaults.standard.integer(forKey: "motionBadgeSize") } ?? 40
  var lastCount = 0
  var timer: Timer?
  var started = 0.0
  let testing = CommandLine.arguments.contains("--check")
  var side: CGFloat { CGFloat(size) }
  func cache(_ app: NSRunningApplication) {
    guard app.activationPolicy == .regular, let im = app.icon else { return }
    icons[app.processIdentifier] = artwork(im, side: side)
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    if !testing {
      let duplicate = NSWorkspace.shared.runningApplications.contains {
        $0.processIdentifier != getpid() && $0.executableURL?.lastPathComponent == "WindowBadge"
      }
      if duplicate {
        let alert = NSAlert()
        alert.messageText = tr("alreadyRunning")
        alert.informativeText = tr("quitFirst")
        alert.runModal()
        NSApp.terminate(nil)
        return
      }
      status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
      status.button?.image = menuIcon()
      let menu = NSMenu()
      menu.delegate = self
      status.menu = menu
      if !AX.isTrusted() { AX.promptForTrust() }
    }
    resetScreens()
    NotificationCenter.default.addObserver(
      self, selector: #selector(resetScreens),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    for app in NSWorkspace.shared.runningApplications { cache(app) }
    let nc = NSWorkspace.shared.notificationCenter
    nc.addObserver(
      self, selector: #selector(changed(_:)), name: NSWorkspace.didTerminateApplicationNotification,
      object: nil)
    nc.addObserver(
      self, selector: #selector(changed(_:)), name: NSWorkspace.didLaunchApplicationNotification,
      object: nil)
    for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
      nc.addObserver(self, selector: #selector(woke), name: name, object: nil)
    }
    started = CACurrentMediaTime()
    tick()
    if testing {
      DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
        print(
          "peak", self.lastCount, "remaining", self.shown.count, "clickThrough",
          self.surfaces.allSatisfy(\.ignoresMouseEvents))
        NSApp.terminate(nil)
      }
    }
  }
  @objc func changed(_ note: Notification) {
    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    else { return }
    if note.name == NSWorkspace.didTerminateApplicationNotification {
      icons.removeValue(forKey: app.processIdentifier)
    } else {
      cache(app)
    }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    func add(_ s: String, _ action: Selector? = nil) -> NSMenuItem {
      let item = menu.addItem(withTitle: s, action: action, keyEquivalent: "")
      item.target = self
      return item
    }
    let version =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    _ = add(tr(enabled ? "running" : "paused", version))
    if !trusted {
      _ = add(tr("grant"), #selector(settings))
    } else {
      _ = add(tr("allowed") + method)
    }
    if !entryReport.isEmpty { _ = add(entryReport) }
    if lastCount > 0 { _ = add(tr("count", lastCount)) }
    menu.addItem(.separator())
    _ = add(enabled ? tr("pause") : tr("resume"), #selector(toggle))
    for n in [32, 40, 48, 56] {
      let item = add(tr("size", n), #selector(resize(_:)))
      item.tag = n
      item.state = n == size ? .on : .off
    }
    menu.addItem(.separator())
    _ = add(tr("quit"), #selector(quit))
  }
  @objc func settings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(url)
    }
  }
  @objc func toggle() {
    enabled.toggle()
    resetSession()
    tick()
  }
  @objc func resize(_ item: NSMenuItem) {
    size = item.tag
    UserDefaults.standard.set(size, forKey: "motionBadgeSize")
    resetSession()
    icons.removeAll()
    tick()
  }
  @objc func quit() { NSApp.terminate(nil) }
  @objc func resetScreens() {
    let screens = NSScreen.screens.map(\.frame)
    guard screens != surfaces.map(\.frame) else { return }
    resetSession()
    surfaces = screens.map { Canvas(frame: $0) }
  }

  @objc func woke() {
    // The display bounds can be identical even when the old panel is unusable.
    resetSession()
    reader = Reader()
    origins.removeAll()
    nextOrigin = 0
    checkedTrust = -.infinity
    surfaces = NSScreen.screens.map { Canvas(frame: $0.frame) }
    log.notice("Wake: refreshed display panels and window manager connection")
    tick()
  }

  func checkPanels(at now: Double) {
    guard visible, !escaped, let id = gate.session, now >= checkPanelAt else { return }
    checkPanelAt = now + 0.12
    let missing = surfaces.filter { panel in
      guard !(panel.plane.sublayers ?? []).isEmpty else { return false }
      return !panel.isVisible || !reader.activeIDs.contains(UInt32(clamping: panel.windowNumber))
    }
    guard !missing.isEmpty else {
      missedChecks = 0
      return
    }
    missedChecks += 1
    if missedChecks < 3 {
      for panel in missing { panel.orderFrontRegardless() }
      return
    }
    // Limit allocations when the system keeps an overlay offscreen.
    guard !rebuiltThisEntry else {
      if missedChecks == 3 { log.error("Panel still missing after recovery") }
      return
    }
    guard reader.committed() == id, reader.strip == stripID else { return }
    rebuiltThisEntry = true
    let frames = prepared
    let verification = checkAt
    hide()
    surfaces = NSScreen.screens.map { Canvas(frame: $0.frame) }
    prepare(frames)
    for badge in shown.values { badge.animations.removeAll() }
    play()
    checkAt = verification
    log.notice("Recreated overlay after three missed visibility checks")
  }

  func resetSession() {
    if let monitor {
      NSEvent.removeMonitor(monitor)
      self.monitor = nil
    }
    hide()
    stripID = nil
    reentry = Reentry()
    missingSince = nil
    axSeen = false
    lastRead = -Double.infinity
    gate = Gate()
    rebuiltThisEntry = false
  }
  func cancelEntry() {
    guard stripID != nil, !escaped else { return }
    reentry.escape(gate.session)
    hide()
    CATransaction.flush()
    if testing { print("cancel ms", Int((CACurrentMediaTime() - started) * 1000)) }
  }
  func hide() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for c in surfaces {
      c.plane.isHidden = true
      if c.isVisible { c.orderOut(nil) }
      c.plane.sublayers = nil
    }
    CATransaction.commit()
    shown.removeAll(keepingCapacity: true)
    visible = false
    missedChecks = 0
    checkAt = 0
    prepared.removeAll(keepingCapacity: true)
  }
  func prepare(_ frames: Frames) {
    guard !frames.isEmpty, frames != prepared, !visible else { return }
    hide()
    prepared = frames
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for (k, f) in frames {
      if icons[k.pid] == nil, let a = NSRunningApplication(processIdentifier: k.pid) { cache(a) }
      let point = CGPoint(x: f.minX + side / 2, y: top - f.minY - side / 2)
      guard let icon = icons[k.pid],
        let canvas = surfaces.first(where: { $0.frame.contains(point) })
      else { continue }
      let badge = Badge(icon, side: side)
      shown[k] = badge
      badge.prepare(
        f, top: top, scale: min(1, (min(f.width, f.height) - 8) / side), canvas: canvas,
        reduce: reduce, origin: origins[k])
    }
    CATransaction.commit()
    if testing { print("prepared ms", Int((CACurrentMediaTime() - started) * 1000), shown.count) }
  }
  func play() {
    guard gate.session != nil, !escaped, !visible, !shown.isEmpty else { return }
    let remaining = max(0, min(0.220, confirmedAt + 0.220 - CACurrentMediaTime()))
    visible = true
    checkPanelAt = CACurrentMediaTime() + 0.12
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for badge in shown.values { badge.play(remaining: remaining) }
    for c in surfaces where !(c.plane.sublayers ?? []).isEmpty {
      c.plane.isHidden = false
      c.orderFrontRegardless()
    }
    CATransaction.commit()
    CATransaction.flush()
    lastCount = shown.count
    if testing {
      print(
        "remaining ms", Int(remaining * 1000), "entry ms",
        Int((CACurrentMediaTime() - started) * 1000), "count", shown.count, "samples",
        gate.attempts, "animated",
        shown.values.filter { $0.sprite.animation(forKey: "arrival") != nil }.count)
    }
  }
  func update(_ now: Double) {
    if now - checkedTrust > 1 {
      let ok = AX.isTrusted()
      if ok != trusted {
        resetSession()
        trusted = ok
      }
      checkedTrust = now
    }
    let id = reader.committed()
    if stripID != reader.strip {
      if stripID != nil { nextOrigin = now + 0.55 }
      resetSession()
      stripID = reader.strip
      if stripID != nil && trusted {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
          guard event.keyCode == 53 else { return }
          MainActor.assumeIsolated { self?.cancelEntry() }
        }
      }
    }
    guard stripID != nil else {
      if now >= nextOrigin {
        origins = reader.snapshot()
        nextOrigin = now + 1.2
      }
      return
    }
    nextOrigin = now + 0.55
    if gate.session != nil && gate.session != id {
      hide()
      gate = Gate()
      axSeen = false
      lastRead = -.infinity
      missingSince = nil
    }
    let displays = trusted ? reader.displays() : []
    let wasEscaped = escaped
    guard reentry.allows(id, hasAX: !displays.isEmpty) else { return }
    if wasEscaped {
      gate = Gate()
      axSeen = false
      lastRead = -.infinity
      missingSince = nil
    }
    if let id, gate.session == nil {
      gate.reset(id, at: now)
      rebuiltThisEntry = false
      confirmedAt = now
      if testing { print("confirm ms", Int((now - started) * 1000), "preloaded", shown.count) }
    }
    if trusted {
      if displays.isEmpty && axSeen {
        if missingSince == nil { missingSince = now }
        if now - (missingSince ?? now) < 0.055 { return }
        hide()
        if let id {
          gate.reset(id, at: now)
          log.notice("Accessibility targets disappeared, waiting for stable layout")
        }
        axSeen = false
        lastRead = -.infinity
        return
      }
      if !displays.isEmpty {
        missingSince = nil
        axSeen = true
        if !visible && shown.isEmpty
          && (now - lastRead > 0.035 || (id != nil && lastRead < confirmedAt))
        {
          lastRead = now
          let frames = reader.targets(displays)
          if !frames.isEmpty { prepare(frames) }
        }
      }
    }
    guard let id, !escaped else { return }
    if !visible && !shown.isEmpty && !displays.isEmpty {
      // Re-check the cheap marker after a potentially slow AX query.
      guard reader.committed() == id, reader.strip == stripID else { return }
      let cached = lastRead < confirmedAt
      method = cached ? tr("cached") : tr("direct")
      play()
      entryReport = tr("latency", Int((CACurrentMediaTime() - confirmedAt) * 1000))
      checkAt = now + 0.42
      return
    }
    if visible {
      checkPanels(at: now)
      // Check once after the animation, e.g. one app with windows on different Spaces.
      if checkAt > 0 && now >= checkAt {
        checkAt = 0
        let final = reader.snapshot()
        let valid = final.filter { icons[$0.key.pid] != nil }
        let mismatch =
          valid.count != shown.count
          || valid.contains { key, f in
            !prepared.contains { k, rect in
              k.pid == key.pid && abs(rect.minX - f.minX) < 4 && abs(rect.minY - f.minY) < 4
            }
          }
        if mismatch && !valid.isEmpty && !reader.displays().isEmpty {
          hide()
          prepare(valid)
          for b in shown.values { b.animations.removeAll() }
          play()
        }
      }
      return
    }
    if let frames = gate.ready(now, read: reader.snapshot), reader.committed() == id {
      entryReport = ""
      method = tr("fallback")
      prepare(frames)
      play()
    }
  }
  @objc func tick() {
    timer?.invalidate()
    guard enabled else { return }
    let now = CACurrentMediaTime()
    update(now)
    let dt: Double =
      stripID == nil ? 0.025 : (escaped ? 0.045 : (trusted ? (visible ? 0.016 : 0.008) : 0.025))
    timer = Timer(
      timeInterval: dt, target: self, selector: #selector(tick), userInfo: nil, repeats: false)
    timer?.tolerance = 0.001
    if let timer { RunLoop.main.add(timer, forMode: .common) }
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let agent = Agent()
app.delegate = agent
app.run()
