import AppKit

enum LoadLevel {
    case normal, high, critical

    init(_ percent: Double) {
        switch percent {
        case 95...: self = .critical
        case 85...: self = .high
        default: self = .normal
        }
    }

    var warning: NSColor? {
        switch self {
        case .normal: nil
        case .high: .systemOrange
        case .critical: .systemRed
        }
    }
}

@MainActor
final class MenuBarApp: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var watcher: DispatchSourceFileSystemObject?
    private var panel: Process?
    private var panelClosed = -Double.infinity
    private var shown: [Int]?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.target = self
        item.button?.action = #selector(toggle)
        Settings().turnOnLoginItemOnce()
        watch()
        check()
        let timer = Timer(timeInterval: 30 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = 5 * 60
        RunLoop.main.add(timer, forMode: .common)
    }

    private func check() {
        update()
        guard !Settings().enabled.isEmpty, Snapshot.load()?.isOlder(than: 5 * 60) ?? true else { return }
        try? Mode.fetch.process().run()
    }

    // Sees every new snapshot, also one that the panel asked for. Saving replaces the file, so this watches its folder.
    private func watch() {
        try? FileManager.default.createDirectory(at: Snapshot.folder, withIntermediateDirectories: true)
        let folder = open(Snapshot.folder.path, O_EVTONLY)
        guard folder >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.update() }
        }
        source.activate()
        watcher = source
    }

    private func update() {
        guard let button = item.button else { return }
        let snapshot = Snapshot.load()?.only(Settings().enabled)
        let rings = snapshot?.fullest()?.ringWindows(at: .now).map(\.usedPercent) ?? []
        let rounded = rings.map { Int($0.rounded()) }
        if shown != rounded {
            shown = rounded
            button.image = Self.icon(rings)
        }
        let label = (snapshot?.quotas ?? []).map { quota in
            "\(quota.service.name) \(quota.currentWindows(at: .now).first?.usedPercent.percentText ?? "–")"
        }.joined(separator: " · ")
        button.toolTip = label
        button.setAccessibilityLabel("AI plan usage: \(label)")
    }

    // The rings of the card with the fullest limit: weekly outside, 5-hour inside.
    static func icon(_ rings: [Double]) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            for (used, radius) in zip(rings.isEmpty ? [0] : rings, [7.7, 4.2]) {
                func arc(_ fraction: Double, _ color: NSColor) {
                    let path = NSBezierPath()
                    path.appendArc(
                        withCenter: NSPoint(x: 9, y: 9), radius: radius,
                        startAngle: 90, endAngle: 90 - 360 * min(fraction, 0.9999), clockwise: true)
                    path.lineWidth = 2.4
                    path.lineCapStyle = fraction < 1 ? .round : .butt
                    color.setStroke()
                    path.stroke()
                }
                arc(1, .labelColor.withAlphaComponent(0.28))
                if used > 0 { arc(used / 100, LoadLevel(used).warning ?? .labelColor) }
            }
            return true
        }
        image.isTemplate = rings.allSatisfy { LoadLevel($0) == .normal }
        return image
    }

    @objc private func toggle() {
        if let panel {
            panel.terminate()
            return
        }
        // The click that closes the panel must not open it again.
        guard ProcessInfo.processInfo.systemUptime - panelClosed > 0.45 else { return }
        guard let button = item.button, let window = button.window else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let process = Mode.panel.process([NSStringFromPoint(NSPoint(x: rect.midX, y: rect.minY))])
        process.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            Task { @MainActor in self?.panelDidClose(status) }
        }
        guard (try? process.run()) != nil else { return }
        panel = process
        DispatchQueue.main.async { button.highlight(self.panel != nil) }
    }

    private func panelDidClose(_ status: Int32) {
        if status == Mode.quitStatus { NSApp.terminate(nil) }
        panel = nil
        panelClosed = ProcessInfo.processInfo.systemUptime
        item.button?.highlight(false)
        update()
    }

    func applicationWillTerminate(_ notification: Notification) { panel?.terminate() }
}
