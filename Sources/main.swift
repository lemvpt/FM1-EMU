// FM-1 Emulator — a native macOS front end for the fm1-live engine (MIT, see the engine's LICENSE).
// The engine (fm1-live --embed) runs the firmware and plays the audio; this app shows its panel in a
// window with a toolbar, switches firmwares, and turns the computer keyboard into notes and controls
// through a key map the user edits in Preferences.

import Cocoa

signal(SIGPIPE, SIG_IGN)

let PW = 1280, PH = 820   // the panel's size in pixels (engine: panel.rs)

// MARK: - Actions and key map

struct ActionDef { let id: String; let title: String; let group: String; let repeats: Bool }

let noteNames = ["F3","F♯3","G3","G♯3","A3","A♯3","B3","C4","C♯4","D4","D♯4","E4","F4","F♯4","G4","G♯4","A4","A♯4","B4","C5","C♯5","D5","D♯5","E5","F5","F♯5","G5"]
let buttonNames = ["OCT−","OCT+","FX","SCL","ENV","LFO","EDIT","GLO","HOME","SAVE","ARP","SEQ","PLAY","REC"]
let encNames = ["SELECT","PRESETS","ALGORITHM","KNOB 1","KNOB 2","KNOB 3","KNOB 4"]   // the engine's order

let allActions: [ActionDef] = {
    var a: [ActionDef] = []
    for (i, n) in noteNames.enumerated() { a.append(ActionDef(id: "note.\(14 + i)", title: n, group: "Notes (piano keys)", repeats: false)) }
    for (i, n) in buttonNames.enumerated() { a.append(ActionDef(id: "btn.\(i)", title: n, group: "Panel buttons", repeats: false)) }
    for (i, n) in encNames.enumerated() {
        a.append(ActionDef(id: "enc.\(i).-", title: "\(n)  turn left", group: "Encoders", repeats: true))
        a.append(ActionDef(id: "enc.\(i).+", title: "\(n)  turn right", group: "Encoders", repeats: true))
    }
    a.append(ActionDef(id: "app.volDown", title: "MASTER volume down", group: "Application", repeats: true))
    a.append(ActionDef(id: "app.volUp", title: "MASTER volume up", group: "Application", repeats: true))
    a.append(ActionDef(id: "app.prevFW", title: "Previous firmware", group: "Application", repeats: false))
    a.append(ActionDef(id: "app.nextFW", title: "Next firmware", group: "Application", repeats: false))
    a.append(ActionDef(id: "app.rec", title: "Record WAV (start / stop)", group: "Application", repeats: false))
    a.append(ActionDef(id: "app.labels", title: "Show controller labels", group: "Application", repeats: false))
    a.append(ActionDef(id: "app.panic", title: "All notes off", group: "Application", repeats: false))
    return a
}()
let actionByID = Dictionary(uniqueKeysWithValues: allActions.map { ($0.id, $0) })

struct Binding: Codable, Equatable { var action: String; var keyCode: Int; var mods: UInt; var label: String }

let modMask: NSEvent.ModifierFlags = [.shift, .control, .option, .command]

func comboLabel(_ mods: UInt, _ key: String) -> String {
    let m = NSEvent.ModifierFlags(rawValue: mods)
    return (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "") + (m.contains(.shift) ? "⇧" : "") + (m.contains(.command) ? "⌘" : "") + key
}

let keyNames: [Int: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑",
    122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    117: "⌦", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟"]

func keyLabel(for e: NSEvent) -> String {
    if let n = keyNames[Int(e.keyCode)] { return n }
    return (e.charactersIgnoringModifiers ?? "?").uppercased()
}

func defaultBindings() -> [Binding] {
    // ANSI key codes. Piano: A W S E D F T G Y H U J K O L P ; '  =  C4 … F5 (the engine's own layout)
    let piano: [(Int, String)] = [(0,"A"),(13,"W"),(1,"S"),(14,"E"),(2,"D"),(3,"F"),(17,"T"),(5,"G"),(16,"Y"),(4,"H"),(32,"U"),(38,"J"),(40,"K"),(31,"O"),(37,"L"),(35,"P"),(41,";"),(39,"'")]
    var b: [Binding] = []
    for (i, k) in piano.enumerated() { b.append(Binding(action: "note.\(21 + i)", keyCode: k.0, mods: 0, label: k.1)) }
    let top: [(Int, String)] = [(18,"1"),(19,"2"),(20,"3"),(21,"4"),(23,"5"),(22,"6"),(26,"7"),(28,"8"),(25,"9"),(29,"0")]
    for (i, k) in top.enumerated() { b.append(Binding(action: "btn.\(2 + i)", keyCode: k.0, mods: 0, label: k.1)) }
    b.append(Binding(action: "btn.0", keyCode: 6, mods: 0, label: "Z"))
    b.append(Binding(action: "btn.1", keyCode: 7, mods: 0, label: "X"))
    b.append(Binding(action: "btn.12", keyCode: 49, mods: 0, label: "Space"))
    b.append(Binding(action: "btn.13", keyCode: 49, mods: NSEvent.ModifierFlags.shift.rawValue, label: "⇧Space"))
    let opt = NSEvent.ModifierFlags.option.rawValue, shift = NSEvent.ModifierFlags.shift.rawValue, cmd = NSEvent.ModifierFlags.command.rawValue
    func enc(_ i: Int, _ minus: (Int, UInt, String), _ plus: (Int, UInt, String)) {
        b.append(Binding(action: "enc.\(i).-", keyCode: minus.0, mods: minus.1, label: comboLabel(minus.1, minus.2)))
        b.append(Binding(action: "enc.\(i).+", keyCode: plus.0, mods: plus.1, label: comboLabel(plus.1, plus.2)))
    }
    enc(0, (123, 0, "←"), (124, 0, "→"))
    enc(1, (125, 0, "↓"), (126, 0, "↑"))
    enc(2, (43, 0, ","), (47, 0, "."))
    enc(3, (27, 0, "-"), (24, 0, "="))
    enc(4, (33, 0, "["), (30, 0, "]"))
    enc(5, (27, opt, "-"), (24, opt, "="))
    enc(6, (33, opt, "["), (30, opt, "]"))
    b.append(Binding(action: "app.volDown", keyCode: 125, mods: shift, label: "⇧↓"))
    b.append(Binding(action: "app.volUp", keyCode: 126, mods: shift, label: "⇧↑"))
    b.append(Binding(action: "app.prevFW", keyCode: 33, mods: cmd, label: "⌘["))
    b.append(Binding(action: "app.nextFW", keyCode: 30, mods: cmd, label: "⌘]"))
    b.append(Binding(action: "app.rec", keyCode: 99, mods: 0, label: "F3"))
    b.append(Binding(action: "app.labels", keyCode: 122, mods: 0, label: "F1"))
    b.append(Binding(action: "app.panic", keyCode: 53, mods: 0, label: "⎋"))
    return b
}

// MARK: - Settings

final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    var bindings: [Binding] {
        didSet { if let data = try? JSONEncoder().encode(bindings) { d.set(data, forKey: "bindings.v1") }; NotificationCenter.default.post(name: .keymapChanged, object: nil) }
    }
    var velocity: Int { get { d.object(forKey: "velocity") as? Int ?? 100 } set { d.set(newValue, forKey: "velocity") } }
    var theme: String { get { d.string(forKey: "theme") ?? "default" } set { d.set(newValue, forKey: "theme") } }
    var mhz: Int { get { d.object(forKey: "mhz") as? Int ?? 240 } set { d.set(newValue, forKey: "mhz") } }
    var latency: Int { get { d.object(forKey: "latency") as? Int ?? 50 } set { d.set(newValue, forKey: "latency") } }
    /// MIDI inputs: nil = every input; otherwise the chosen devices (empty = none)
    var midiInDevices: [String]? {
        get { if d.object(forKey: "midiIn.all") as? Bool == false { return d.stringArray(forKey: "midiIn.devices") ?? [] }
              if d.object(forKey: "midi") as? Bool == false { return [] }   // the old on/off switch
              return nil }
        set { if let v = newValue { d.set(false, forKey: "midiIn.all"); d.set(v, forKey: "midiIn.devices") } else { d.set(true, forKey: "midiIn.all"); d.removeObject(forKey: "midi") } }
    }
    var midiInFilter: Int { get { d.integer(forKey: "midiIn.filter") } set { d.set(newValue, forKey: "midiIn.filter") } }   // 0 = omni
    var midiInChannel: Int { get { d.integer(forKey: "midiIn.channel") } set { d.set(newValue, forKey: "midiIn.channel") } } // 0 = as played
    /// MIDI out (the firmware's USB-MIDI): nil = off, "virtual" = a virtual port other apps connect to, else a device name
    var midiOut: String? { get { d.string(forKey: "midiOut") } set { d.set(newValue, forKey: "midiOut") } }
    var midiOutChannel: Int { get { d.integer(forKey: "midiOut.channel") } set { d.set(newValue, forKey: "midiOut.channel") } }
    var midiSeen: [String: Bool] { get { d.dictionary(forKey: "midiSeen") as? [String: Bool] ?? [:] } set { d.set(newValue, forKey: "midiSeen") } }
    var recordDir: String? { get { d.string(forKey: "recordDir") } set { d.set(newValue, forKey: "recordDir") } }
    var lastFirmware: String? { get { d.string(forKey: "lastFirmware") } set { d.set(newValue, forKey: "lastFirmware") } }
    var extraFirmwares: [String] { get { d.stringArray(forKey: "extraFirmwares") ?? [] } set { d.set(newValue, forKey: "extraFirmwares") } }
    init() {
        if let data = d.data(forKey: "bindings.v1"), let b = try? JSONDecoder().decode([Binding].self, from: data) { bindings = b }
        else { bindings = defaultBindings() }
    }
    func binding(for action: String) -> Binding? { bindings.first { $0.action == action } }
    func set(_ action: String, keyCode: Int, mods: UInt, label: String) {
        var b = bindings.filter { $0.action != action && !($0.keyCode == keyCode && $0.mods == mods) }
        b.append(Binding(action: action, keyCode: keyCode, mods: mods, label: label))
        bindings = b
    }
    func clear(_ action: String) { bindings = bindings.filter { $0.action != action } }
    func resetKeys() { bindings = defaultBindings() }
}
extension Notification.Name {
    static let keymapChanged = Notification.Name("keymapChanged")
    static let recordDirChanged = Notification.Name("recordDirChanged")
    static let engineSettingsChanged = Notification.Name("engineSettingsChanged")
}

// MARK: - Firmware discovery

struct Firmware: Equatable { let url: URL; var name: String { url.deletingPathExtension().lastPathComponent } }

func appSupportDir() -> URL {
    let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FM-1 Emulator")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}

/// MIDI inputs and outputs, as the engine names them.
func listMIDIDevices() -> (ins: [String], outs: [String]) {
    let p = Process(); let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: Engine.enginePath()); p.arguments = ["--midi-list"]
    p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return ([], []) }
    let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    var ins: [String] = [], outs: [String] = []
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
        let f = line.split(separator: "\t", maxSplits: 1).map(String.init)
        if f.count == 2 { if f[0] == "in" { ins.append(f[1]) } else if f[0] == "out" { outs.append(f[1]) } }
    }
    return (ins, outs)
}

/// Firmware folders: next to the app, and a `firmware` folder next to the app.
func firmwareFolders() -> [URL] {
    let beside = Bundle.main.bundleURL.deletingLastPathComponent()
    return [beside, beside.appendingPathComponent("firmware", isDirectory: true)]
}

func scanFirmwares() -> [Firmware] {
    var out: [Firmware] = []
    var seen = Set<String>()
    func add(_ u: URL) { if seen.insert(u.resolvingSymlinksInPath().path).inserted { out.append(Firmware(url: u)) } }
    for dir in firmwareFolders() {
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for u in items.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
        where u.pathExtension.lowercased() == "fwsc" { add(u) }
    }
    for p in Settings.shared.extraFirmwares where FileManager.default.fileExists(atPath: p) { add(URL(fileURLWithPath: p)) }
    return out
}

// MARK: - Frame store

final class FrameStore {
    let lock = NSLock()
    let pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: PW * PH)
    private var ctx: CGContext
    init() {
        pixels.initialize(repeating: 0xFF18191B, count: PW * PH)
        ctx = CGContext(data: pixels, width: PW, height: PH, bitsPerComponent: 8, bytesPerRow: PW * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    }
    func image() -> CGImage? { lock.lock(); defer { lock.unlock() }; return ctx.makeImage() }
}

// MARK: - Engine process

final class Engine {
    let firmware: Firmware
    private let proc = Process()
    private let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
    private let writeQ = DispatchQueue(label: "engine.write")
    private(set) var running = false
    var stopping = false
    var onFrame: (() -> Void)?
    var onStatus: ((String) -> Void)?
    var onRecording: ((String?) -> Void)?
    var onMidi: ((Int) -> Void)?
    var onLearning: ((String?) -> Void)?
    var onNote: ((String) -> Void)?
    var onExit: ((Int32, String) -> Void)?
    private var lastErr: [String] = []
    private let store: FrameStore

    init(firmware: Firmware, store: FrameStore) { self.firmware = firmware; self.store = store }

    static func enginePath() -> String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/fm1-live").path
    }

    func start() throws {
        let s = Settings.shared
        let flash = appSupportDir().appendingPathComponent("flash-\(firmware.name).bin").path
        proc.executableURL = URL(fileURLWithPath: Engine.enginePath())
        let mapFile = appSupportDir().appendingPathComponent("midi-map.json")
        if !FileManager.default.fileExists(atPath: mapFile.path) {   // MIDI learn's file: everything passes to the firmware until something is learned
            try? "{\n  \"name\": \"FM-1 Emulator\",\n  \"keys_mode\": \"midi\",\n  \"bindings\": []\n}\n".write(to: mapFile, atomically: true, encoding: .utf8)
        }
        let midiIn = s.midiInDevices.map { $0.isEmpty ? "none" : $0.joined(separator: "|") } ?? "all"
        var args = ["--embed", "--fwsc", firmware.url.path, "--flash", flash, "--theme", s.theme,
                    "--mhz", String(s.mhz), "--latency", String(s.latency), "--midi", midiIn, "--map", mapFile.path,
                    "--midi-filter", String(s.midiInFilter), "--midi-ch", String(s.midiInChannel)]
        if let out = s.midiOut { args += ["--usb", "--midi-out", out, "--midi-out-ch", String(s.midiOutChannel)] }
        proc.arguments = args
        if let r = s.recordDir { var env = ProcessInfo.processInfo.environment; env["FM1_REC_DIR"] = r; proc.environment = env }
        proc.standardInput = inPipe; proc.standardOutput = outPipe; proc.standardError = errPipe
        proc.terminationHandler = { [weak self] p in
            guard let self = self else { return }
            self.running = false
            let msg = self.lastErr.suffix(3).joined(separator: "\n")
            DispatchQueue.main.async { self.onExit?(p.terminationStatus, msg) }
        }
        try proc.run()
        running = true
        let outFD = outPipe.fileHandleForReading.fileDescriptor
        let errFH = errPipe.fileHandleForReading
        Thread.detachNewThread { [weak self] in self?.readFrames(fd: outFD) }
        Thread.detachNewThread { [weak self] in
            var buf = Data()
            while true {
                let chunk = errFH.availableData
                if chunk.isEmpty { break }
                buf.append(chunk)
                while let nl = buf.firstIndex(of: 10) {
                    let line = String(decoding: buf[buf.startIndex..<nl], as: UTF8.self)
                    buf.removeSubrange(buf.startIndex...nl)
                    self?.handleLine(line)
                }
            }
        }
    }

    private func handleLine(_ line: String) {
        if line.hasPrefix("@status ") { let t = String(line.dropFirst(8)); DispatchQueue.main.async { self.onStatus?(t) } }
        else if line.hasPrefix("@rec ") { let t = String(line.dropFirst(5)); DispatchQueue.main.async { self.onRecording?(t == "off" ? nil : t) } }
        else if line.hasPrefix("@midi ") { let v = Int(line.dropFirst(6)) ?? 0; DispatchQueue.main.async { self.onMidi?(v) } }
        else if line.hasPrefix("@learning ") { let t = String(line.dropFirst(10)); DispatchQueue.main.async { self.onLearning?(t == "off" ? nil : t) } }
        else if line == "@learned" { DispatchQueue.main.async { self.onNote?("MIDI mapping saved") } }
        else if line.hasPrefix("@error ") { let t = String(line.dropFirst(7)); DispatchQueue.main.async { self.onNote?(t) } }
        else if !line.isEmpty { lastErr.append(line); if lastErr.count > 20 { lastErr.removeFirst() } }
    }

    private func readExactly(_ fd: Int32, _ p: UnsafeMutableRawPointer, _ n: Int) -> Bool {
        var got = 0
        while got < n {
            let r = read(fd, p + got, n - got)
            if r <= 0 { if r < 0 && errno == EINTR { continue }; return false }
            got += r
        }
        return true
    }

    private func readFrames(fd: Int32) {
        var head = [UInt32](repeating: 0, count: 5)
        let tmp = UnsafeMutablePointer<UInt32>.allocate(capacity: PW * PH)
        defer { tmp.deallocate() }
        var lastPost = DispatchTime.now()
        var posted = false
        while true {
            if !readExactly(fd, &head, 20) { return }
            guard head[0] == 0x46314D46, Int(head[1]) == PW, Int(head[2]) == PH else { return }  // "FM1F"
            let y0 = Int(head[3]), rows = Int(head[4])
            guard y0 + rows <= PH else { return }
            if !readExactly(fd, tmp, rows * PW * 4) { return }
            store.lock.lock()
            memcpy(store.pixels + y0 * PW, tmp, rows * PW * 4)
            store.lock.unlock()
            let now = DispatchTime.now()
            if !posted || now.uptimeNanoseconds - lastPost.uptimeNanoseconds > 12_000_000 {
                posted = true; lastPost = now
                DispatchQueue.main.async { [weak self] in self?.onFrame?() }
            } else {
                // a frame came too soon after the last post: show it with the next one
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in self?.onFrame?() }
            }
        }
    }

    func send(_ line: String) {
        guard running else { return }
        let data = (line + "\n").data(using: .utf8)!
        writeQ.async { [weak self] in try? self?.inPipe.fileHandleForWriting.write(contentsOf: data) }
    }

    /// Ask the engine to quit (it saves its flash) and wait for it; force it after `timeout`.
    func stop(timeout: TimeInterval = 3) {
        stopping = true
        guard proc.isRunning else { return }
        send("quit")
        let t0 = Date()
        while proc.isRunning && Date().timeIntervalSince(t0) < timeout { usleep(20_000) }
        if proc.isRunning { proc.terminate(); usleep(200_000) }
    }
}

// MARK: - Panel view

final class PanelView: NSView {
    var engine: Engine?
    let store: FrameStore
    let message = NSTextField(wrappingLabelWithString: "")
    init(store: FrameStore) {
        self.store = store
        super.init(frame: NSRect(x: 0, y: 0, width: 960, height: 615))
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedRed: 0.094, green: 0.098, blue: 0.106, alpha: 1).cgColor
        layer?.contentsGravity = .resizeAspect
        layer?.magnificationFilter = .linear
        layer?.minificationFilter = .trilinear
        message.alignment = .center
        message.textColor = NSColor(white: 0.85, alpha: 1)
        message.font = .systemFont(ofSize: 15)
        message.translatesAutoresizingMaskIntoConstraints = false
        addSubview(message)
        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.centerYAnchor.constraint(equalTo: centerYAnchor),
            message.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.8),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) {}
    override func keyUp(with e: NSEvent) {}
    override func viewDidChangeBackingProperties() { layer?.contentsScale = window?.backingScaleFactor ?? 2 }

    func refresh() {
        layer?.contents = store.image()
    }
    func showMessage(_ s: String?) { message.stringValue = s ?? ""; message.isHidden = (s == nil) }

    private func panelRect() -> NSRect {
        let s = min(bounds.width / CGFloat(PW), bounds.height / CGFloat(PH))
        let w = CGFloat(PW) * s, h = CGFloat(PH) * s
        return NSRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }
    private func panelPoint(_ e: NSEvent) -> (Double, Double) {
        let p = convert(e.locationInWindow, from: nil), r = panelRect()
        return (Double((p.x - r.minX) / r.width) * Double(PW), Double((r.maxY - p.y) / r.height) * Double(PH))
    }
    override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self)
         let (x, y) = panelPoint(e); engine?.send(String(format: "m %.1f %.1f 1", x, y)) }
    override func mouseDragged(with e: NSEvent) { let (x, y) = panelPoint(e); engine?.send(String(format: "m %.1f %.1f 1", x, y)) }
    override func rightMouseDown(with e: NSEvent) { let (x, y) = panelPoint(e); engine?.send(String(format: "rc %.1f %.1f", x, y)) }
    override func mouseUp(with e: NSEvent) { let (x, y) = panelPoint(e); engine?.send(String(format: "m %.1f %.1f 0", x, y)) }
    override func scrollWheel(with e: NSEvent) {
        let (x, y) = panelPoint(e)
        // a notch is a click; trackpads send many small deltas, which the engine accumulates
        let dy = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 12 : e.scrollingDeltaY
        engine?.send(String(format: "s %.1f %.1f %.3f", x, y, dy))
    }
}

// MARK: - Key recorder button (Preferences)

final class KeyRecorder: NSButton {
    var action_id = ""
    var recording = false { didSet { refreshTitle() } }
    func refreshTitle() {
        if recording { title = "Press keys…" }
        else { title = Settings.shared.binding(for: action_id)?.label ?? "—" }
    }
    override var acceptsFirstResponder: Bool { true }
    override func resignFirstResponder() -> Bool { recording = false; return super.resignFirstResponder() }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self); recording = true }
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if recording { capture(e); return true }
        return super.performKeyEquivalent(with: e)
    }
    override func keyDown(with e: NSEvent) { if recording { capture(e) } else { super.keyDown(with: e) } }
    func capture(_ e: NSEvent) {
        let kc = Int(e.keyCode)
        let mods = e.modifierFlags.intersection(modMask).rawValue
        recording = false
        if kc == 53 && mods == 0 { window?.makeFirstResponder(nil); return }               // Esc: cancel
        if (kc == 51 || kc == 117) && mods == 0 { Settings.shared.clear(action_id); return }  // Delete: unbind
        Settings.shared.set(action_id, keyCode: kc, mods: mods, label: comboLabel(mods, keyLabel(for: e)))
        window?.makeFirstResponder(nil)
    }
}

// MARK: - Preferences

final class PrefsController: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    enum Row { case header(String), item(ActionDef) }
    var rows: [Row] = []
    let window: NSWindow
    let table = NSTableView()
    var tabs: NSTabView!
    var velLabel = NSTextField(labelWithString: "")

    override init() {
        var last = ""
        for a in allActions { if a.group != last { rows.append(.header(a.group)); last = a.group }; rows.append(.item(a)) }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 660), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        window.title = "Preferences"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 460, height: 420)
        window.delegate = self
        let tabs = NSTabView()
        tabs.addTabViewItem(keysTab())
        tabs.addTabViewItem(engineTab())
        tabs.addTabViewItem(midiTab())
        self.tabs = tabs
        window.contentView = tabs
        NotificationCenter.default.addObserver(self, selector: #selector(reloadTable), name: .keymapChanged, object: nil)
        window.center()
    }

    func show(tab: String? = nil) {
        if let t = tab { tabs.selectTabViewItem(withIdentifier: t) }
        if tab == "midi" { buildMidi() }
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    @objc func reloadTable() { table.reloadData() }

    func keysTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "keys"); item.label = "Keyboard"
        let root = NSView()
        let hint = NSTextField(wrappingLabelWithString: "Click a shortcut, then press the key or combination (⇧ ⌃ ⌥ ⌘ + key) you want. Esc cancels, Delete clears. A combination already in use moves to the new action.")
        hint.font = .systemFont(ofSize: 11); hint.textColor = .secondaryLabelColor
        let c1 = NSTableColumn(identifier: .init("action")); c1.title = "Action"; c1.width = 230
        let c2 = NSTableColumn(identifier: .init("key")); c2.title = "Shortcut"; c2.width = 120
        let c3 = NSTableColumn(identifier: .init("clear")); c3.title = ""; c3.width = 44; c3.maxWidth = 44; c3.minWidth = 44
        [c1, c2, c3].forEach(table.addTableColumn)
        table.dataSource = self; table.delegate = self
        table.rowHeight = 26
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.usesAlternatingRowBackgroundColors = false
        table.headerView = nil
        table.selectionHighlightStyle = .none
        let scroll = NSScrollView(); scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder
        let reset = NSButton(title: "Restore Defaults", target: self, action: #selector(resetKeys))
        for v in [hint, scroll, reset] { v.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(v) }
        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
            hint.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12), hint.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12), scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: reset.topAnchor, constant: -10),
            reset.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12), reset.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10),
        ])
        item.view = root
        return item
    }

    @objc func resetKeys() { Settings.shared.resetKeys() }

    // table
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tv: NSTableView, isGroupRow row: Int) -> Bool { if case .header = rows[row] { return true }; return false }
    func tableView(_ tv: NSTableView, shouldSelectRow row: Int) -> Bool { false }
    func tableView(_ tv: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .header(let g):
            let t = NSTextField(labelWithString: g); t.font = .boldSystemFont(ofSize: 12); return t
        case .item(let a):
            switch col?.identifier.rawValue {
            case "action": return NSTextField(labelWithString: a.title)
            case "key":
                let b = KeyRecorder(title: "", target: nil, action: nil)
                b.bezelStyle = .rounded; b.action_id = a.id; b.refreshTitle(); b.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
                return b
            default:
                let b = NSButton(image: NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete shortcut")!, target: self, action: #selector(clearOne(_:)))
                b.isBordered = false; b.identifier = .init(a.id); b.toolTip = "Delete this shortcut"
                b.translatesAutoresizingMaskIntoConstraints = false
                let c = NSView(); c.addSubview(b)
                NSLayoutConstraint.activate([b.centerYAnchor.constraint(equalTo: c.centerYAnchor), b.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 6)])
                return c
            }
        }
    }
    @objc func clearOne(_ b: NSButton) { if let id = b.identifier?.rawValue { Settings.shared.clear(id) } }

    // engine tab
    func engineTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "engine"); item.label = "Sound & Engine"
        let s = Settings.shared
        let grid = NSGridView()
        grid.rowSpacing = 14; grid.columnSpacing = 12
        let vel = NSSlider(value: Double(s.velocity), minValue: 1, maxValue: 127, target: self, action: #selector(velChanged(_:)))
        velLabel = NSTextField(labelWithString: "\(s.velocity)")
        let velRow = NSStackView(views: [vel, velLabel]); velRow.spacing = 8
        vel.widthAnchor.constraint(equalToConstant: 200).isActive = true
        grid.addRow(with: [label("Keyboard note velocity:"), velRow])

        let theme = NSPopUpButton(); theme.target = self; theme.action = #selector(themeChanged(_:))
        let themes = [("default","Grey (Classic)"),("cool-gray","Cool Gray"),("black","Black"),("orange","Orange"),("black-green","Black & Green"),("purple","Purple"),("white-blue","White & Blue")]
        for (k, n) in themes { theme.addItem(withTitle: n); theme.lastItem?.representedObject = k; if k == s.theme { theme.select(theme.lastItem) } }
        grid.addRow(with: [label("Panel color:"), theme])

        let mhz = NSPopUpButton(); mhz.target = self; mhz.action = #selector(mhzChanged(_:))
        for v in [120, 160, 200, 240] { mhz.addItem(withTitle: "\(v) MHz\(v == 240 ? " (real FM-1)" : "")"); mhz.lastItem?.tag = v; if v == s.mhz { mhz.select(mhz.lastItem) } }
        grid.addRow(with: [label("Emulated clock:"), mhz])

        let lat = NSPopUpButton(); lat.target = self; lat.action = #selector(latChanged(_:))
        for v in [25, 50, 80, 120] { lat.addItem(withTitle: "\(v) ms"); lat.lastItem?.tag = v; if v == s.latency { lat.select(lat.lastItem) } }
        grid.addRow(with: [label("Audio buffer:"), lat])

        // recordings folder: a field that shows (and lets you select) the whole path, the buttons under it
        let pathField = NSTextField(wrappingLabelWithString: "")
        pathField.isSelectable = true; pathField.isEditable = false; pathField.isBezeled = true; pathField.drawsBackground = true
        pathField.bezelStyle = .squareBezel; pathField.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        pathField.maximumNumberOfLines = 3; pathField.lineBreakMode = .byCharWrapping
        pathField.translatesAutoresizingMaskIntoConstraints = false
        pathField.widthAnchor.constraint(equalToConstant: 320).isActive = true
        pathField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        recLabel = pathField; updateRecLabel()
        let choose = NSButton(title: "Change…", target: self, action: #selector(chooseRecDir))
        let defaultB = NSButton(title: "Default", target: self, action: #selector(defaultRecDir))
        let btnRow = NSStackView(views: [choose, defaultB]); btnRow.spacing = 8
        let recCol = NSStackView(views: [pathField, btnRow]); recCol.orientation = .vertical; recCol.alignment = .leading; recCol.spacing = 8
        grid.addRow(with: [label("Recordings folder:"), recCol])
        grid.row(at: grid.numberOfRows - 1).yPlacement = .top

        let note = NSTextField(wrappingLabelWithString: "Clock, buffer, color and folder take effect by restarting the current firmware (done automatically). If the sound crackles, lower the clock or raise the buffer.")
        note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
        grid.addRow(with: [NSGridCell.emptyContentView, note])
        grid.column(at: 0).xPlacement = .trailing
        let root = NSView(); grid.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: root.topAnchor, constant: 24),
            grid.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            note.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
        ])
        item.view = root
        return item
    }
    var recLabel = NSTextField(labelWithString: "")
    func updateRecLabel() { recLabel.stringValue = Settings.shared.recordDir ?? "~/Music/fm1-emu (default)" }
    @objc func chooseRecDir() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.prompt = "Choose"; p.message = "Folder for saved audio recordings"
        p.beginSheetModal(for: window) { [weak self] r in
            guard r == .OK, let u = p.url else { return }
            Settings.shared.recordDir = u.path; self?.updateRecLabel()
            NotificationCenter.default.post(name: .recordDirChanged, object: nil)
        }
    }
    @objc func defaultRecDir() { Settings.shared.recordDir = nil; updateRecLabel(); NotificationCenter.default.post(name: .recordDirChanged, object: nil) }
    func label(_ s: String) -> NSTextField { NSTextField(labelWithString: s) }
    @objc func velChanged(_ s: NSSlider) { Settings.shared.velocity = s.integerValue; velLabel.stringValue = "\(s.integerValue)" }
    @objc func themeChanged(_ p: NSPopUpButton) { Settings.shared.theme = p.selectedItem?.representedObject as? String ?? "default"; NotificationCenter.default.post(name: .engineSettingsChanged, object: nil) }
    @objc func mhzChanged(_ p: NSPopUpButton) { Settings.shared.mhz = p.selectedItem?.tag ?? 240; NotificationCenter.default.post(name: .engineSettingsChanged, object: nil) }
    @objc func latChanged(_ p: NSPopUpButton) { Settings.shared.latency = p.selectedItem?.tag ?? 50; NotificationCenter.default.post(name: .engineSettingsChanged, object: nil) }

    // MARK: MIDI tab
    var midiIns: [String] = [], midiOuts: [String] = []
    let midiRoot = NSView()
    func midiTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "midi"); item.label = "MIDI"
        item.view = midiRoot
        buildMidi()
        return item
    }
    func chanPopup(_ first: String, selected: Int, action: Selector) -> NSPopUpButton {
        let p = NSPopUpButton(); p.target = self; p.action = action
        p.addItem(withTitle: first); p.lastItem?.tag = 0
        for c in 1...16 { p.addItem(withTitle: "Channel \(c)"); p.lastItem?.tag = c }
        p.selectItem(withTag: selected)
        return p
    }
    func buildMidi() {
        midiRoot.subviews.forEach { $0.removeFromSuperview() }
        let s = Settings.shared
        let devs = listMIDIDevices(); midiIns = devs.ins; midiOuts = devs.outs
        let grid = NSGridView(); grid.rowSpacing = 12; grid.columnSpacing = 12

        // inputs
        let all = NSButton(checkboxWithTitle: "All inputs", target: self, action: #selector(midiAllChanged(_:)))
        all.state = s.midiInDevices == nil ? .on : .off
        var inViews: [NSView] = [all]
        if midiIns.isEmpty { let l = NSTextField(labelWithString: "No MIDI inputs found"); l.textColor = .secondaryLabelColor; inViews.append(l) }
        for (i, n) in midiIns.enumerated() {
            let c = NSButton(checkboxWithTitle: n, target: self, action: #selector(midiDevChanged(_:))); c.tag = i
            c.state = (s.midiInDevices == nil || s.midiInDevices!.contains(n)) ? .on : .off
            c.isEnabled = s.midiInDevices != nil
            inViews.append(c)
        }
        let inCol = NSStackView(views: inViews); inCol.orientation = .vertical; inCol.alignment = .leading; inCol.spacing = 6
        grid.addRow(with: [label("MIDI in devices:"), inCol]); grid.row(at: grid.numberOfRows - 1).yPlacement = .top
        grid.addRow(with: [label("Listen on:"), chanPopup("All channels (omni)", selected: s.midiInFilter, action: #selector(inFilterChanged(_:)))])
        grid.addRow(with: [label("Send to firmware as:"), chanPopup("As played", selected: s.midiInChannel, action: #selector(inChChanged(_:)))])

        // outputs
        let out = NSPopUpButton(); out.target = self; out.action = #selector(outChanged(_:))
        out.addItem(withTitle: "Off"); out.lastItem?.representedObject = ""
        out.addItem(withTitle: "Virtual port (other apps connect to it)"); out.lastItem?.representedObject = "virtual"
        for n in midiOuts { out.addItem(withTitle: n); out.lastItem?.representedObject = n }
        if let cur = s.midiOut {
            if let it = out.itemArray.first(where: { ($0.representedObject as? String) == cur }) { out.select(it) }
            else { out.addItem(withTitle: "\(cur) (not connected)"); out.lastItem?.representedObject = cur; out.select(out.lastItem) }
        }
        grid.addRow(with: [label("MIDI out device:"), out])
        grid.addRow(with: [label("Output channel:"), chanPopup("As sent by firmware", selected: s.midiOutChannel, action: #selector(outChChanged(_:)))])

        let refresh = NSButton(title: "Refresh Devices", target: self, action: #selector(refreshMidi))
        let reset = NSButton(title: "Reset Learned Mappings…", target: self, action: #selector(resetLearn))
        let btns = NSStackView(views: [refresh, reset]); btns.spacing = 8
        grid.addRow(with: [NSGridCell.emptyContentView, btns])

        let note = NSTextField(wrappingLabelWithString: "MIDI in feeds the firmware's MIDI IN jack (the toolbar MIDI icon lights when the running firmware has set it up). “Send to firmware as” moves incoming notes to one channel, for firmware that listens on a fixed one.\n\nMIDI out is the firmware's USB-MIDI output (firmware with a USB-MIDI function; turning it on connects the emulated USB cable).\n\nMIDI learn: right-click a knob, button or MASTER on the panel, then move or press a control on your MIDI device. Right-click again to cancel, Delete to unbind. Mappings are saved automatically. Changes here restart the current firmware.")
        note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
        grid.addRow(with: [NSGridCell.emptyContentView, note])
        grid.column(at: 0).xPlacement = .trailing
        grid.translatesAutoresizingMaskIntoConstraints = false; midiRoot.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: midiRoot.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: midiRoot.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: midiRoot.trailingAnchor, constant: -20),
            note.widthAnchor.constraint(lessThanOrEqualToConstant: 330),
        ])
    }
    func restartEngine() { NotificationCenter.default.post(name: .engineSettingsChanged, object: nil) }
    @objc func refreshMidi() { buildMidi() }
    @objc func midiAllChanged(_ b: NSButton) {
        Settings.shared.midiInDevices = b.state == .on ? nil : midiIns
        buildMidi(); restartEngine()
    }
    @objc func midiDevChanged(_ b: NSButton) {
        var cur = Settings.shared.midiInDevices ?? midiIns
        let n = midiIns[b.tag]
        if b.state == .on { if !cur.contains(n) { cur.append(n) } } else { cur.removeAll { $0 == n } }
        Settings.shared.midiInDevices = cur; restartEngine()
    }
    @objc func inFilterChanged(_ p: NSPopUpButton) { Settings.shared.midiInFilter = p.selectedItem?.tag ?? 0; restartEngine() }
    @objc func inChChanged(_ p: NSPopUpButton) { Settings.shared.midiInChannel = p.selectedItem?.tag ?? 0; restartEngine() }
    @objc func outChanged(_ p: NSPopUpButton) {
        let v = p.selectedItem?.representedObject as? String ?? ""
        Settings.shared.midiOut = v.isEmpty ? nil : v; restartEngine()
    }
    @objc func outChChanged(_ p: NSPopUpButton) { Settings.shared.midiOutChannel = p.selectedItem?.tag ?? 0; restartEngine() }
    @objc func resetLearn() {
        let a = NSAlert(); a.messageText = "Reset all learned MIDI mappings?"
        a.informativeText = "Knobs, buttons and MASTER go back to being unmapped."
        a.addButton(withTitle: "Reset"); a.addButton(withTitle: "Cancel")
        a.beginSheetModal(for: window) { r in
            guard r == .alertFirstButtonReturn else { return }
            try? FileManager.default.removeItem(at: appSupportDir().appendingPathComponent("midi-map.json"))
            NotificationCenter.default.post(name: .engineSettingsChanged, object: nil)
        }
    }
}

// MARK: - Firmware search field

final class SearchField: NSTextField {
    override func mouseDown(with e: NSEvent) {
        let wasEditing = currentEditor() != nil
        super.mouseDown(with: e)
        if !wasEditing { currentEditor()?.selectAll(nil) }   // click the name: everything selected, ready to type over
    }
}

/// The suggestion rows: hover only highlights; a click (or Enter, from the field) activates.
final class SuggestionList: NSView {
    static let rowH: CGFloat = 32
    var items: [String] = [] { didSet { setFrameSize(NSSize(width: frame.width, height: CGFloat(items.count) * Self.rowH + 10)); needsDisplay = true } }
    var highlighted: Int? { didSet { needsDisplay = true } }
    var checked: Int?
    var onActivate: ((Int) -> Void)?
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    func rowRect(_ i: Int) -> NSRect { NSRect(x: 6, y: 5 + CGFloat(i) * Self.rowH, width: bounds.width - 12, height: Self.rowH) }
    func row(at p: NSPoint) -> Int? { let i = Int((p.y - 5) / Self.rowH); return (p.y >= 5 && i >= 0 && i < items.count) ? i : nil }
    override func draw(_ dirty: NSRect) {
        for i in 0..<items.count {
            let r = rowRect(i)
            guard r.intersects(dirty) else { continue }
            let hot = i == highlighted
            if hot { NSColor.controlAccentColor.setFill(); NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill() }
            let color: NSColor = hot ? .white : .labelColor
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13.5), .foregroundColor: color]
            let t = NSAttributedString(string: items[i], attributes: attrs)
            t.draw(at: NSPoint(x: r.minX + 10, y: r.midY - t.size().height / 2))
            if i == checked {
                let c = NSAttributedString(string: "✓", attributes: attrs)
                c.draw(at: NSPoint(x: r.maxX - 24, y: r.midY - c.size().height / 2))
            }
        }
    }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { if let i = row(at: convert(e.locationInWindow, from: nil)) { highlighted = i } }
    override func mouseDown(with e: NSEvent) { if let i = row(at: convert(e.locationInWindow, from: nil)) { onActivate?(i) } }
    /// After the rows scrolled under a still mouse: the row under it is the hot one.
    func hoverFromMouse() {
        guard let w = window else { return }
        let p = convert(w.mouseLocationOutsideOfEventStream, from: nil)
        if visibleRect.contains(p), let i = row(at: p) { highlighted = i }
    }
}

final class WheelScrollView: NSScrollView {
    var onWheel: (() -> Void)?
    override func scrollWheel(with e: NSEvent) { super.scrollWheel(with: e); onWheel?() }
}

final class SuggestPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A list under a field, as a child window that never takes the keyboard.
final class SuggestPopup {
    let panel: SuggestPanel
    let list = SuggestionList()
    let scroll = WheelScrollView()
    var monitor: Any?
    var wheelUntil = Date.distantPast
    weak var anchor: NSView?
    var onActivate: ((Int) -> Void)? { didSet { list.onActivate = onActivate } }
    var isOpen: Bool { panel.isVisible }
    var highlighted: Int? { list.highlighted }
    static let maxRows = 10

    init() {
        panel = SuggestPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.hidesOnDeactivate = false; panel.level = .popUpMenu
        let fx = NSVisualEffectView(); fx.material = .menu; fx.state = .active; fx.blendingMode = .behindWindow
        fx.wantsLayer = true; fx.layer?.cornerRadius = 10; fx.layer?.masksToBounds = true
        fx.layer?.borderWidth = 0.5; fx.layer?.borderColor = NSColor(calibratedWhite: 0.5, alpha: 0.5).cgColor
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.documentView = list; scroll.translatesAutoresizingMaskIntoConstraints = false
        fx.addSubview(scroll)
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: fx.topAnchor), scroll.bottomAnchor.constraint(equalTo: fx.bottomAnchor),
                                     scroll.leadingAnchor.constraint(equalTo: fx.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: fx.trailingAnchor)])
        panel.contentView = fx
        scroll.onWheel = { [weak self] in self?.wheelUntil = Date().addingTimeInterval(0.6) }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main) { [weak self] _ in
            // only the wheel moves the hot row with the mouse; the arrow keys keep their own
            if let s = self, Date() < s.wheelUntil { s.list.hoverFromMouse() }
        }
    }

    func show(items: [String], highlight: Int?, checked: Int?, anchor: NSView) {
        self.anchor = anchor
        list.items = items; list.highlighted = highlight; list.checked = checked
        let w = anchor.bounds.width
        list.setFrameSize(NSSize(width: w, height: list.frame.height))
        let h = min(list.frame.height, CGFloat(Self.maxRows) * SuggestionList.rowH + 10)
        guard let win = anchor.window else { return }
        let r = win.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        panel.setFrame(NSRect(x: r.minX, y: r.minY - h - 4, width: w, height: h), display: true)
        if panel.parent == nil { win.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
        if let hl = highlight { list.scrollToVisible(list.rowRect(hl).insetBy(dx: 0, dy: -4)) } else { list.scroll(.zero) }
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in
                if let s = self, s.isOpen, e.window !== s.panel {
                    let inField = s.anchor.map { a in a.window === e.window && a.bounds.contains(a.convert(e.locationInWindow, from: nil)) } ?? false
                    if !inField { s.close() }
                }
                return e
            }
        }
    }

    func move(_ d: Int) {
        let n = list.items.count
        guard n > 0 else { return }
        let i = max(0, min(n - 1, (list.highlighted ?? (d > 0 ? -1 : n)) + d))
        list.highlighted = i
        list.scrollToVisible(list.rowRect(i).insetBy(dx: 0, dy: -4))
    }

    func close() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }
}

// MARK: - Footer

/// A full-width message bar. Normal: the performance line on a dark ground. Alert: the whole bar painted.
final class FooterView: NSView {
    static let height: CGFloat = 26
    enum Kind { case info, alert, ok }
    let label = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        set("", .info)
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ text: String, _ kind: Kind) {
        label.stringValue = text
        switch kind {
        case .info:
            layer?.backgroundColor = NSColor(calibratedWhite: 0.11, alpha: 1).cgColor
            label.textColor = NSColor(calibratedWhite: 0.68, alpha: 1)
            label.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        case .alert:
            layer?.backgroundColor = NSColor(calibratedRed: 0.80, green: 0.20, blue: 0.17, alpha: 1).cgColor
            label.textColor = .white
            label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        case .ok:
            layer?.backgroundColor = NSColor(calibratedRed: 0.16, green: 0.50, blue: 0.28, alpha: 1).cgColor
            label.textColor = .white
            label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        }
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSToolbarDelegate, NSWindowDelegate, NSMenuDelegate, NSTextFieldDelegate {
    var window: NSWindow!
    var panel: PanelView!
    let store = FrameStore()
    var engine: Engine?
    var generation = 0
    var firmwares: [Firmware] = []
    var current: Firmware?
    let popup = SearchField()
    let suggest = SuggestPopup()
    let fwBox = NSView()
    let chevron = NSButton()
    var filtered: [Firmware] = []
    var typing = false
    let recButton = NSButton()
    let midiButton = NSButton()
    let footer = FooterView()
    var perf = ""
    var note: String?
    var midiState = 0
    var learning: String?
    var bannerTimer: Timer?
    lazy var prefs = PrefsController()
    var held: [Int: (action: String, id: Int)] = [:]   // keyCode -> what its key-down did
    var recording = false
    var status = ""
    var firmwareMenu = NSMenu(title: "Firmware")
    var monitor: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenus()
        panel = PanelView(store: store)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 615),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        let container = NSView()
        panel.translatesAutoresizingMaskIntoConstraints = false
        footer.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(panel); container.addSubview(footer)
        NSLayoutConstraint.activate([
            panel.topAnchor.constraint(equalTo: container.topAnchor),
            panel.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: footer.topAnchor),
            footer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: FooterView.height),
        ])
        window.contentView = container
        window.setContentSize(NSSize(width: 960, height: 615 + FooterView.height))
        window.contentMinSize = NSSize(width: 640, height: 410 + FooterView.height)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = "FM-1 Emulator"
        window.setFrameAutosaveName("MainWindow")
        if !window.setFrameUsingName("MainWindow") { window.center() }
        window.toolbarStyle = .unified
        let tb = NSToolbar(identifier: "main"); tb.delegate = self; tb.displayMode = .iconOnly; tb.allowsUserCustomization = false
        window.toolbar = tb
        popup.delegate = self
        popup.placeholderString = "Search firmware…"
        popup.bezelStyle = .roundedBezel; popup.isEditable = true; popup.isSelectable = true
        popup.font = .systemFont(ofSize: 13); popup.lineBreakMode = .byTruncatingTail; popup.usesSingleLineMode = true
        popup.translatesAutoresizingMaskIntoConstraints = false
        chevron.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Show all firmwares")
        chevron.isBordered = false; chevron.imagePosition = .imageOnly; chevron.target = self; chevron.action = #selector(toggleList)
        chevron.toolTip = "Show all firmwares"
        chevron.translatesAutoresizingMaskIntoConstraints = false
        fwBox.translatesAutoresizingMaskIntoConstraints = false
        fwBox.addSubview(popup); fwBox.addSubview(chevron)
        NSLayoutConstraint.activate([
            fwBox.widthAnchor.constraint(equalToConstant: 280), fwBox.heightAnchor.constraint(equalToConstant: 26),
            popup.leadingAnchor.constraint(equalTo: fwBox.leadingAnchor), popup.trailingAnchor.constraint(equalTo: fwBox.trailingAnchor),
            popup.centerYAnchor.constraint(equalTo: fwBox.centerYAnchor), popup.heightAnchor.constraint(equalToConstant: 24),
            chevron.trailingAnchor.constraint(equalTo: fwBox.trailingAnchor, constant: -6), chevron.centerYAnchor.constraint(equalTo: fwBox.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 16),
        ])
        suggest.onActivate = { [weak self] i in self?.activate(index: i) }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(panel)

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in self?.handleKey(e) ?? e }
        NotificationCenter.default.addObserver(self, selector: #selector(engineSettingsChanged), name: .engineSettingsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(engineSettingsChanged), name: .recordDirChanged, object: nil)
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.rescan(keepSelection: true) }

        rescan(keepSelection: false)
        let remembered = Settings.shared.lastFirmware
        if let fw = firmwares.first(where: { $0.url.path == remembered }) ?? firmwares.first { load(fw) }
        else { panel.showMessage("No firmware found.\n\nPut .fwsc firmware files next to this app or in a “firmware” folder next to it,\nor choose Firmware ▸ Open Firmware File…") }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { engine?.stop() }
    /// The panel keeps its proportions; the footer is a fixed strip under it.
    func windowWillResize(_ sender: NSWindow, to size: NSSize) -> NSSize {
        guard sender === window else { return size }
        let content = sender.contentRect(forFrameRect: NSRect(origin: .zero, size: size)).size
        let w = content.width
        let fit = NSSize(width: w, height: (w * CGFloat(PH) / CGFloat(PW)).rounded() + FooterView.height)
        return sender.frameRect(forContentRect: NSRect(origin: .zero, size: fit)).size
    }
    func refreshFooter() {
        if let t = learning {
            footer.set("MIDI LEARN — \(t): move or press a control on your MIDI device   ·   right-click it again to cancel   ·   ⌫ unbind   ·   Esc stop", .alert)
        } else if let n = note { footer.set(n, .ok) }
        else { footer.set(perf, .info) }
    }
    func windowDidResignKey(_ n: Notification) { if (n.object as? NSWindow) === window { releaseAll() } }

    // MARK: firmware loading

    func rescan(keepSelection: Bool) {
        let list = scanFirmwares()
        guard list != firmwares else { return }
        firmwares = list
        rebuildPopup()
    }

    func rebuildPopup() {
        popup.isEnabled = !firmwares.isEmpty
        chevron.isEnabled = !firmwares.isEmpty
        filtered = firmwares
        showCurrentName()
        refreshFirmwareMenu()
    }
    func label(_ f: Firmware) -> String { f.name + (Settings.shared.midiSeen[f.name] == true ? "   ♪" : "") }
    func showCurrentName() {
        guard !typing else { return }
        popup.stringValue = firmwares.isEmpty ? "" : (current.map(label) ?? "")
    }

    // Search: prefix matches first, then substring, then letters in order ("slp" finds sloop)
    func rank(_ f: Firmware, _ q: String) -> Int? {
        let n = f.name.lowercased()
        if n.hasPrefix(q) { return 0 }
        if n.contains(q) { return 1 }
        var it = n.makeIterator()
        for c in q { var ok = false; while let d = it.next() { if d == c { ok = true; break } }; if !ok { return nil } }
        return 2
    }
    func applyFilter() {
        let q = popup.stringValue.replacingOccurrences(of: "♪", with: "").trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty || !typing { filtered = firmwares }
        else { filtered = firmwares.compactMap { f in rank(f, q).map { (f, $0) } }.sorted { $0.1 < $1.1 }.map { $0.0 } }
    }
    /// Show the suggestions. Opening and moving through them never loads anything.
    func showSuggestions(highlight: Int?) {
        guard !filtered.isEmpty else { suggest.close(); return }
        let cur = current.flatMap { c in filtered.firstIndex(of: c) }
        suggest.show(items: filtered.map(label), highlight: highlight, checked: cur, anchor: fwBox)
    }
    @objc func toggleList() {
        if suggest.isOpen { suggest.close(); return }
        rescan(keepSelection: true)
        window.makeFirstResponder(popup)
        typing = false; applyFilter()
        showSuggestions(highlight: current.flatMap { filtered.firstIndex(of: $0) })
    }
    func activate(index i: Int) {
        guard i >= 0, i < filtered.count else { return }
        let fw = filtered[i]
        suggest.close(); typing = false
        load(fw)
        showCurrentName()
        window.makeFirstResponder(panel)
    }
    func controlTextDidBeginEditing(_ n: Notification) { typing = true }
    func controlTextDidChange(_ n: Notification) {
        typing = true
        applyFilter()
        showSuggestions(highlight: filtered.isEmpty ? nil : 0)   // the best match is the one Enter takes
    }
    func controlTextDidEndEditing(_ n: Notification) { suggest.close(); typing = false; applyFilter(); showCurrentName() }
    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        guard c === popup else { return false }
        switch sel {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            let d = sel == #selector(NSResponder.moveDown(_:)) ? 1 : -1
            if suggest.isOpen { suggest.move(d) }
            else { applyFilter(); showSuggestions(highlight: current.flatMap { filtered.firstIndex(of: $0) }) }   // arrows only look: nothing loads
            return true
        case #selector(NSResponder.insertNewline(_:)):
            if suggest.isOpen { activate(index: suggest.highlighted ?? 0) }
            else { window.makeFirstResponder(panel) }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            suggest.close(); typing = false; applyFilter(); showCurrentName()
            window.makeFirstResponder(panel)
            return true
        default: return false
        }
    }

    func load(_ fw: Firmware) {
        releaseAll()
        generation += 1
        let gen = generation
        current = fw
        Settings.shared.lastFirmware = fw.url.path
        showCurrentName()
        refreshFirmwareMenu()
        window.title = "FM-1 Emulator — \(fw.name)"
        perf = "Loading…"; note = nil; refreshFooter()
        panel.showMessage(nil)
        panel.engine = nil
        let old = engine
        engine = nil
        recording = false; updateRecButton()
        midiState = 0; learning = nil; refreshFooter(); updateMidiButton()
        DispatchQueue.global().async { [weak self] in
            old?.stop()   // the old run quits first: it frees the audio device and saves its flash
            DispatchQueue.main.async {
                guard let self = self, gen == self.generation else { return }
                let e = Engine(firmware: fw, store: self.store)
                e.onFrame = { [weak self] in if gen == self?.generation { self?.panel.refresh() } }
                e.onStatus = { [weak self] s in if gen == self?.generation { self?.perf = s; self?.refreshFooter() } }
                e.onRecording = { [weak self] p in
                    guard gen == self?.generation else { return }
                    self?.recording = p != nil; self?.updateRecButton()
                }
                e.onMidi = { [weak self] v in
                    guard gen == self?.generation else { return }
                    self?.midiState = v
                    var seen = Settings.shared.midiSeen
                    seen[fw.name] = v != 0
                    Settings.shared.midiSeen = seen
                    self?.updateMidiButton(); self?.rebuildPopup()
                }
                e.onLearning = { [weak self] t in
                    guard gen == self?.generation else { return }
                    self?.learning = t
                    self?.refreshFooter()
                }
                e.onNote = { [weak self] t in
                    guard gen == self?.generation else { return }
                    self?.note = t; self?.refreshFooter()
                    self?.bannerTimer?.invalidate()
                    self?.bannerTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { _ in self?.note = nil; self?.refreshFooter() }
                }
                e.onExit = { [weak self] code, msg in
                    guard let self = self, gen == self.generation, !e.stopping else { return }
                    self.perf = "Stopped"; self.refreshFooter()
                    self.panel.showMessage("“\(fw.name)” stopped (exit \(code)).\n\n\(msg)")
                }
                do { try e.start(); self.engine = e; self.panel.engine = e }
                catch { self.panel.showMessage("Cannot start the engine:\n\(error.localizedDescription)") }
            }
        }
    }

    @objc func engineSettingsChanged() { if let c = current { load(c) } }

    func step(_ d: Int) {
        guard !firmwares.isEmpty else { return }
        let i = current.flatMap { firmwares.firstIndex(of: $0) } ?? -1
        load(firmwares[((i + d) % firmwares.count + firmwares.count) % firmwares.count])
    }

    @objc func openFirmware() {
        let p = NSOpenPanel()
        p.allowedContentTypes = []; p.allowsOtherFileTypes = true
        p.message = "Choose an FM-1 firmware package (.fwsc)"
        p.begin { [weak self] r in
            guard r == .OK, let u = p.url, let self = self else { return }
            var extra = Settings.shared.extraFirmwares
            if !extra.contains(u.path) { extra.append(u.path); Settings.shared.extraFirmwares = extra }
            self.rescan(keepSelection: true)
            self.load(Firmware(url: u))
        }
    }
    @objc func revealFirmwareFolder() {
        let beside = Bundle.main.bundleURL.deletingLastPathComponent()
        let f = beside.appendingPathComponent("firmware")
        if FileManager.default.fileExists(atPath: f.path) { NSWorkspace.shared.open(f) } else { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
    }
    @objc func rescanNow() { firmwares = []; rescan(keepSelection: true) }
    @objc func menuPickFirmware(_ m: NSMenuItem) { if let u = m.representedObject as? URL { load(Firmware(url: u)) } }
    @objc func nextFW() { step(1) }
    @objc func prevFW() { step(-1) }
    @objc func restartFW() { if let c = current { load(c) } }

    // MARK: menus and toolbar

    func buildMenus() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let app = NSMenu()
        app.addItem(withTitle: "About FM-1 Emulator", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Preferences…", action: #selector(showPrefs), keyEquivalent: ",")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide FM-1 Emulator", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit FM-1 Emulator", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app

        let editItem = NSMenuItem(); main.addItem(editItem)
        let em = NSMenu(title: "Edit")
        em.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        em.addItem(.separator())
        em.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        em.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        em.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        em.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = em

        let fwItem = NSMenuItem(); main.addItem(fwItem)
        fwItem.submenu = firmwareMenu

        let ctl = NSMenuItem(); main.addItem(ctl)
        let cm = NSMenu(title: "Controls")
        cm.addItem(withTitle: "Record WAV (start / stop)", action: #selector(toggleRec), keyEquivalent: "")
        cm.addItem(withTitle: "Show Controller Labels", action: #selector(toggleLabels), keyEquivalent: "")
        cm.addItem(withTitle: "All Notes Off", action: #selector(panic), keyEquivalent: "")
        cm.addItem(withTitle: "MIDI Settings…", action: #selector(showMidiPrefs), keyEquivalent: "")
        cm.addItem(withTitle: "Reset Learned MIDI Mappings…", action: #selector(resetLearned), keyEquivalent: "")
        cm.addItem(.separator())
        cm.addItem(withTitle: "Restart Firmware", action: #selector(restartFW), keyEquivalent: "r")
        cm.addItem(withTitle: "Reveal Recordings", action: #selector(revealRecordings), keyEquivalent: "")
        ctl.submenu = cm

        let winItem = NSMenuItem(); main.addItem(winItem)
        let wm = NSMenu(title: "Window")
        wm.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        wm.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        winItem.submenu = wm
        NSApp.windowsMenu = wm
        NSApp.mainMenu = main
        refreshFirmwareMenu()
    }

    func refreshFirmwareMenu() {
        let m = firmwareMenu
        m.removeAllItems()
        for f in firmwares {
            let it = NSMenuItem(title: f.name + (Settings.shared.midiSeen[f.name] == true ? "   ♪" : ""), action: #selector(menuPickFirmware(_:)), keyEquivalent: "")
            it.representedObject = f.url; it.target = self
            it.state = (f == current) ? .on : .off
            m.addItem(it)
        }
        if firmwares.isEmpty { let it = NSMenuItem(title: "No firmware found", action: nil, keyEquivalent: ""); it.isEnabled = false; m.addItem(it) }
        m.addItem(.separator())
        let n = m.addItem(withTitle: "Next Firmware", action: #selector(nextFW), keyEquivalent: "]"); n.target = self
        let p = m.addItem(withTitle: "Previous Firmware", action: #selector(prevFW), keyEquivalent: "["); p.target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Open Firmware File…", action: #selector(openFirmware), keyEquivalent: "o").target = self
        m.addItem(withTitle: "Rescan Firmware Folders", action: #selector(rescanNow), keyEquivalent: "").target = self
        m.addItem(withTitle: "Show Firmware Folder", action: #selector(revealFirmwareFolder), keyEquivalent: "").target = self
    }

    @objc func showPrefs() { prefs.show() }
    @objc func showMidiPrefs() { prefs.show(tab: "midi"); updateMidiButton() }
    func updateMidiButton() {
        let on = midiState != 0
        midiButton.image = NSImage(systemSymbolName: "pianokeys", accessibilityDescription: "MIDI") ?? NSImage(systemSymbolName: "music.note", accessibilityDescription: "MIDI")
        midiButton.state = on ? .on : .off
        midiButton.contentTintColor = on ? .controlAccentColor : nil
        var what: [String] = []
        if midiState & 1 != 0 { what.append("MIDI IN jack set up") }
        if midiState & 2 != 0 { what.append("USB-MIDI device") }
        midiButton.toolTip = on ? "MIDI: this firmware has \(what.joined(separator: " and ")). Click for MIDI settings."
                                : "No MIDI set up by this firmware (yet). Click for MIDI settings."
    }
    @objc func resetLearned() { prefs.resetLearn() }
    @objc func toggleRec() { engine?.send("rec") }
    @objc func toggleLabels() { engine?.send("labels") }
    @objc func panic() { releaseAll(); for k in 14...40 { engine?.send("k \(k) 0") } }
    @objc func revealRecordings() {
        let dir = Settings.shared.recordDir.map { URL(fileURLWithPath: $0) } ?? FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0].appendingPathComponent("fm1-emu")
        NSWorkspace.shared.open(FileManager.default.fileExists(atPath: dir.path) ? dir : dir.deletingLastPathComponent())
    }
    func updateRecButton() {
        recButton.image = NSImage(systemSymbolName: recording ? "stop.circle.fill" : "record.circle", accessibilityDescription: "Record WAV")
        recButton.contentTintColor = recording ? .systemRed : nil
        recButton.toolTip = recording ? "Stop recording the WAV" : "Record the output to a WAV file (Music/fm1-emu)"
    }

    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { [.init("fw"), .flexibleSpace, .init("midi"), .init("rec"), .init("prefs")] }
    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { [.init("fw"), .flexibleSpace, .init("midi"), .init("rec"), .init("prefs")] }
    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        switch id.rawValue {
        case "fw":
            item.view = fwBox; item.label = "Firmware"; item.paletteLabel = "Firmware"; item.toolTip = "Load a firmware (⌘[ / ⌘] to step through them)"
        case "rec":
            recButton.bezelStyle = .texturedRounded; recButton.isBordered = true; recButton.target = self; recButton.action = #selector(toggleRec)
            updateRecButton()
            item.view = recButton; item.label = "Record"; item.paletteLabel = "Record"
        case "midi":
            midiButton.bezelStyle = .texturedRounded; midiButton.setButtonType(.pushOnPushOff)
            midiButton.target = self; midiButton.action = #selector(showMidiPrefs)
            updateMidiButton()
            item.view = midiButton; item.label = "MIDI"; item.paletteLabel = "MIDI"
        case "prefs":
            let b = NSButton(image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Preferences")!, target: self, action: #selector(showPrefs))
            b.bezelStyle = .texturedRounded; b.toolTip = "Preferences — keys, sound, MIDI (⌘,)"
            item.view = b; item.label = "Preferences"; item.paletteLabel = "Preferences"
        default: return nil
        }
        return item
    }

    // MARK: keyboard

    func releaseAll() {
        for (_, h) in held { perform(h.action, down: false) }
        held.removeAll()
    }

    func handleKey(_ e: NSEvent) -> NSEvent? {
        guard e.window === window, window.isKeyWindow else { return e }
        if window.firstResponder is NSText { return e }   // typing in the firmware search field
        let kc = Int(e.keyCode)
        if e.type == .keyUp {
            if let h = held.removeValue(forKey: kc) { perform(h.action, down: false) }
            return nil   // never let the system see it
        }
        let mods = e.modifierFlags.intersection(modMask).rawValue
        if learning != nil && mods == 0 {
            if kc == 51 || kc == 117 { engine?.send("unbind 0 0"); return nil }
            if kc == 53 { engine?.send("learn-off"); return nil }
        }
        if let b = Settings.shared.bindings.first(where: { $0.keyCode == kc && $0.mods == mods }) {
            if e.isARepeat {
                if actionByID[b.action]?.repeats == true { perform(b.action, down: true) }
                return nil
            }
            // a key held with another combo (e.g. Space, then Shift+Space) releases the earlier one first
            if let old = held[kc] { perform(old.action, down: false) }
            held[kc] = (b.action, kc)
            perform(b.action, down: true)
            return nil
        }
        // unbound keys are swallowed too (no system "bonk"); only ⌘ shortcuts reach the menus
        return e.modifierFlags.contains(.command) ? e : nil
    }

    func perform(_ action: String, down: Bool) {
        let p = action.split(separator: ".").map(String.init)
        switch p[0] {
        case "note":
            let id = Int(p[1])!
            engine?.send(down ? "k \(id) 1 \(Settings.shared.velocity)" : "k \(id) 0")
        case "btn":
            engine?.send("k \(p[1]) \(down ? 1 : 0)")
        case "enc":
            if down { engine?.send("e \(p[1]) \(p[2] == "+" ? 1 : -1)") }
        case "app" where down:
            switch p[1] {
            case "volUp": engine?.send("potd 24")
            case "volDown": engine?.send("potd -24")
            case "nextFW": step(1)
            case "prevFW": step(-1)
            case "rec": toggleRec()
            case "labels": toggleLabels()
            case "panic": panic()
            default: break
            }
        default: break
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
