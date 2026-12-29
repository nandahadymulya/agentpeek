import AppKit

// One small process stays in the menu bar. Checking and the panel run in their own, so their memory is free again when they end.
enum Mode: String {
    case fetch = "--fetch"
    case panel = "--panel"

    static let quitStatus: Int32 = 10

    func process(_ arguments: [String] = []) -> Process {
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = [rawValue] + arguments
        process.qualityOfService = self == .panel ? .userInteractive : .utility
        return process
    }
}

// NSApplication only keeps a weak reference to its delegate.
@MainActor private var appDelegate: NSApplicationDelegate?

let arguments = CommandLine.arguments.dropFirst()
switch arguments.first.flatMap(Mode.init) {
case .fetch:
    Fetch.run(arguments.dropFirst().compactMap(Service.init))
case .panel:
    MainActor.assumeIsolated { launch(PanelApp(anchor: NSPointFromString(arguments.dropFirst().first ?? ""))) }
case nil:
    MainActor.assumeIsolated {
        let twins = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if !twins.contains(where: { $0 != .current }) { launch(MenuBarApp()) }
    }
}

@MainActor func launch(_ delegate: NSApplicationDelegate) {
    appDelegate = delegate
    NSApplication.shared.delegate = delegate
    NSApplication.shared.run()
}
