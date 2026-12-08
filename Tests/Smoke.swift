// Run in a temporary copy of the app bundle so the real localization files load.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let agent = Agent()
let menu = NSMenu()
agent.menuNeedsUpdate(menu)
let titles = menu.items.map(\.title)
let chinese = CommandLine.arguments.contains("--zh")
precondition(titles.contains(chinese ? "退出窗口角标" : "Quit WindowBadge"))
precondition(titles.contains(chinese ? "图标大小  40 pt" : "Badge Size  40 pt"))
precondition(
  titles.contains(chinese ? "授权辅助功能以预读坐标…" : "Enable Accessibility for early placement…"))
precondition(menu.items.filter { $0.state == .on }.count == 1)
var reentry = Reentry()
reentry.escape(19)
precondition(!reentry.allows(19, hasAX: true))
precondition(!reentry.allows(nil, hasAX: false))
precondition(reentry.allows(19, hasAX: true))
let frame = CGRect(x: 90, y: 130, width: 380, height: 300)
let key = WindowKey(pid: getpid(), number: 42)
let frames = [key: frame]
var gate = Gate()
gate.reset(19, at: 0)
precondition(gate.ready(0.1) { frames } == nil)
precondition(gate.ready(0.2) { frames } == nil)
precondition(gate.ready(0.25) { frames } == frames)
precondition(gate.ready(0.4) { frames } == nil)
agent.resetScreens()
agent.icons[key.pid] = artwork(NSImage(named: NSImage.applicationIconName)!, side: 40)!
agent.stripID = 14
agent.prepare(frames)
precondition(!agent.visible && agent.surfaces.allSatisfy { !$0.isVisible })
agent.play()
precondition(!agent.visible)
agent.cancelEntry()
precondition(agent.escaped && agent.shown.isEmpty && !agent.visible)
print(
  "PASS", chinese ? "zh-Hans" : "en", "menu, fallback, hidden preloading, cancellation and reentry")

// Wake must refresh the panel even if the display has exactly the same bounds.
agent.resetSession()
let original = agent.surfaces[0]
let previousReader = agent.reader
agent.enabled = false
agent.woke()
precondition(agent.reader !== previousReader && agent.surfaces[0] !== original)
precondition(!agent.visible && !agent.enabled && agent.timer == nil)
print("PASS wake rebuild with unchanged display bounds and paused state")
