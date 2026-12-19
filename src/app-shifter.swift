// App Shifter: a Thrustmaster gear shifter opens an app, a folder or a website for each gear.
// Part of thrustmaster-app-shifter (MIT license). Runs in the background, started at login by
// ~/Library/LaunchAgents/com.gauraangmalik.appshifter.plist (install.sh sets it up).
//
// A gear acts when it goes in. Neutral does nothing. The settings file is read again on every shift,
// so a change needs no restart.
//
//   app-shifter                  run (what the login item does)
//   app-shifter --check          show what each gear opens, and any mistakes in the settings
//   app-shifter --gear 3         do what gear 3 does, without the shifter (add --dry-run to only show it)
//   app-shifter --list           list game controllers that are plugged in, with their IDs
//   app-shifter --events         print each button as you shift, to find which button a gear is
//   --config <file>              use another settings file
//
// Settings: ~/Library/Application Support/AppShifter/gears.json
// Log:      ~/Library/Logs/AppShifter/app-shifter.log (starts over at 512 KB)
import Foundation
import IOKit.hid

setvbuf(stdout, nil, _IOLBF, 0)

let home = FileManager.default.homeDirectoryForCurrentUser
let args = Array(CommandLine.arguments.dropFirst())
func flag(_ name: String) -> Bool { args.contains(name) }
func value(_ name: String) -> String? {
  guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
  return args[i + 1]
}
let configURL = value("--config").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
  ?? home.appendingPathComponent("Library/Application Support/AppShifter/gears.json")
let logURL = ProcessInfo.processInfo.environment["APPSHIFTER_LOG"].map { URL(fileURLWithPath: $0) }
  ?? home.appendingPathComponent("Library/Logs/AppShifter/app-shifter.log")
let foreground = flag("--check") || flag("--gear") || flag("--list") || flag("--events") || isatty(STDOUT_FILENO) != 0

func log(_ line: String) {
  if foreground { print(line); return }
  let text = "\(ISO8601DateFormatter().string(from: Date())) \(line)\n"
  let fm = FileManager.default
  try? fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
  if let size = (try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? Int, size > 512 * 1024 {
    try? Data().write(to: logURL)
  }
  if let h = try? FileHandle(forWritingTo: logURL) {
    h.seekToEndOfFile(); h.write(Data(text.utf8)); try? h.close()
  } else {
    try? Data(text.utf8).write(to: logURL)
  }
}

// ------------------------------------------------------------------ settings --

struct Gear { let label: String; let name: String; let open: String; let background: Bool; let button: Int }
struct Settings { var vendor = 0x044f; var product = 0xb660; var gears: [Int: Gear] = [:]; var problems: [String] = [] }

func number(_ any: Any?) -> Int? {
  if let n = any as? Int { return n }
  if let s = any as? String { return s.lowercased().hasPrefix("0x") ? Int(s.dropFirst(2), radix: 16) : Int(s) }
  return nil
}

func loadSettings() -> Settings {
  var s = Settings()
  guard let data = try? Data(contentsOf: configURL) else { s.problems.append("can't read \(configURL.path)"); return s }
  guard let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
    s.problems.append("\(configURL.lastPathComponent) isn't valid JSON"); return s
  }
  if let d = raw["device"] as? [String: Any] {
    if let v = number(d["vendor"]) { s.vendor = v } else if d["vendor"] != nil { s.problems.append("device.vendor isn't a number") }
    if let p = number(d["product"]) { s.product = p } else if d["product"] != nil { s.problems.append("device.product isn't a number") }
  }
  guard let gears = raw["gears"] as? [String: Any] else { s.problems.append("no \"gears\" in the settings"); return s }
  for (key, entry) in gears where !key.hasPrefix("_") {
    let label = key.uppercased()
    let standard = label == "R" ? 8 : Int(label)
    guard let d = entry as? [String: Any] else { s.problems.append("gear \(key): expected { \"open\": … }"); continue }
    let button = number(d["button"]) ?? standard ?? 0
    guard button > 0 else { s.problems.append("gear \(key): add \"button\": the number --events shows for it"); continue }
    guard let open = d["open"] as? String, !open.trimmingCharacters(in: .whitespaces).isEmpty else {
      s.problems.append("gear \(key): nothing to open"); continue
    }
    if let other = s.gears[button] { s.problems.append("gear \(key) and gear \(other.label) both use button \(button)"); continue }
    s.gears[button] = Gear(label: label, name: (d["name"] as? String) ?? open, open: open,
                           background: (d["background"] as? Bool) ?? false, button: button)
  }
  return s
}

// What `open` gets: a website or link as is, a path with ~ expanded, anything else is an app's name.
func openArguments(_ g: Gear) -> [String] {
  let target = g.open.trimmingCharacters(in: .whitespaces)
  var out = g.background ? ["-g"] : []
  if target.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil { out.append(target) }
  else if target.hasPrefix("/") || target.hasPrefix("~") { out.append((target as NSString).expandingTildeInPath) }
  else { out += ["-a", target] }
  return out
}

func describe(_ s: Settings) -> String {
  s.gears.values.sorted { $0.button < $1.button }.map { "\($0.label):\($0.name)" }.joined(separator: " ")
}

func engage(button: Int, dryRun: Bool = false) -> Int32 {
  let s = loadSettings()
  for p in s.problems { log("SETTINGS \(p)") }
  guard let g = s.gears[button] else { log("NOTHING button=\(button) (no gear uses it)"); return 1 }
  let a = openArguments(g)
  if dryRun { log("WOULD gear=\(g.label) open \(a.joined(separator: " "))"); return 0 }
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
  p.arguments = a
  do {
    try p.run()
    log("GEAR \(g.label) opened \(g.name)")
    p.terminationHandler = { proc in
      if proc.terminationStatus != 0 { log("ERROR gear=\(g.label) couldn't open \(g.open) (open exit \(proc.terminationStatus))") }
    }
    return 0
  } catch {
    log("ERROR gear=\(g.label) couldn't open \(g.open): \(error.localizedDescription)"); return 1
  }
}

// ------------------------------------------------------------- one-off modes --

if flag("--check") {
  let s = loadSettings()
  print(String(format: "settings: %@\ndevice:   %04x:%04x", configURL.path, s.vendor, s.product))
  for g in s.gears.values.sorted(by: { $0.button < $1.button }) {
    print("gear \(g.label.padding(toLength: 2, withPad: " ", startingAt: 0)) button \(g.button)  \(g.name)  →  open \(openArguments(g).joined(separator: " "))")
  }
  for p in s.problems { print("problem: \(p)") }
  exit(s.problems.isEmpty ? 0 : 1)
}

if let g = value("--gear") {
  let s = loadSettings()
  let label = g.uppercased()
  guard let gear = s.gears.values.first(where: { $0.label == label }) else { print("no gear \(label) in the settings"); exit(1) }
  exit(engage(button: gear.button, dryRun: flag("--dry-run")))
}

// ------------------------------------------------------------------- devices --

func prop(_ device: IOHIDDevice, _ key: String) -> Any? { IOHIDDeviceGetProperty(device, key as CFString) }
func ids(_ device: IOHIDDevice) -> String {
  String(format: "%04lx:%04lx", (prop(device, kIOHIDVendorIDKey) as? Int) ?? 0, (prop(device, kIOHIDProductIDKey) as? Int) ?? 0)
}
func named(_ device: IOHIDDevice) -> String {
  "\((prop(device, kIOHIDManufacturerKey) as? String) ?? "") \((prop(device, kIOHIDProductKey) as? String) ?? "")"
    .trimmingCharacters(in: .whitespaces)
}

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let settings = loadSettings()

if flag("--list") {
  // Joysticks, gamepads and multi-axis controllers: what shifters, wheels and pedals show up as.
  let kinds = [4, 5, 8].map { [kIOHIDDeviceUsagePageKey: 1, kIOHIDDeviceUsageKey: $0] }
  IOHIDManagerSetDeviceMatchingMultiple(manager, kinds as CFArray)
  IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
  let found = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
  if found.isEmpty { print("No game controllers found. Is the shifter plugged in (USB)?") }
  for d in found { print("\(ids(d))  \(named(d))") }
  print(String(format: "The settings look for %04x:%04x. To use another device, set \"device\": { \"vendor\": \"0x…\", \"product\": \"0x…\" }.", settings.vendor, settings.product))
  exit(0)
}

let events = flag("--events")
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: settings.vendor, kIOHIDProductIDKey: settings.product] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, device in log("CONNECTED \(ids(device)) \(named(device))") }, nil)
IOHIDManagerRegisterDeviceRemovalCallback(manager, { _, _, _, _ in log("DISCONNECTED") }, nil)
IOHIDManagerRegisterInputValueCallback(manager, { _, _, _, value in
  let element = IOHIDValueGetElement(value)
  guard IOHIDElementGetUsagePage(element) == 0x09 else { return } // buttons only; the stick's position is noise
  let button = Int(IOHIDElementGetUsage(element)), down = IOHIDValueGetIntegerValue(value) == 1
  if events { print("button \(button) \(down ? "in" : "out")"); return }
  if down { _ = engage(button: button) }
}, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
let opened = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if opened != kIOReturnSuccess {
  log(String(format: "ERROR macOS didn't allow reading the shifter (0x%08x). Allow app-shifter in System Settings → Privacy & Security → Input Monitoring.", opened))
  exit(1)
}
for p in settings.problems { log("SETTINGS \(p)") }
if events { print(String(format: "Watching %04x:%04x. Shift through the gears; Control-C to stop.", settings.vendor, settings.product)) }
else { log(String(format: "WAITING for %04x:%04x  %@", settings.vendor, settings.product, describe(settings))) }
CFRunLoopRun()
