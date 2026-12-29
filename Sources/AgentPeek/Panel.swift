import AppKit
import SwiftUI

@MainActor
final class UsageModel: ObservableObject {
    @Published private(set) var snapshot = Snapshot.load()
    @Published private(set) var isChecking = false
    @Published private(set) var enabled = Settings().enabled

    init() {
        if snapshot?.isOlder(than: 5 * 60) ?? true { check() }
    }

    func check(_ services: [Service] = [], tried: [Service] = []) {
        guard !isChecking else { return }
        let checked = tried + (services.isEmpty ? enabled : services)
        let fetch = Mode.fetch.process(services.map(\.rawValue))
        fetch.terminationHandler = { [weak self] _ in
            Task { @MainActor in self?.didCheck(checked) }
        }
        isChecking = (try? fetch.run()) != nil
    }

    private func didCheck(_ checked: [Service]) {
        snapshot = Snapshot.load()
        isChecking = false
        let missed = enabled.filter { !checked.contains($0) && snapshot?.quota($0) == nil }
        if !missed.isEmpty { check(missed, tried: checked) }
    }

    func set(_ service: Service, on: Bool) {
        Settings().set(service, on: on)
        enabled = Settings().enabled
        if on { check([service]) }
    }

    func quota(_ service: Service) -> Quota {
        snapshot?.quota(service) ?? Quota(service: service)
    }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { exit(0) }
}

@MainActor
final class PanelApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let anchor: NSPoint
    private let panel = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    private let parentExit = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .main)

    init(anchor: NSPoint) { self.anchor = anchor }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A panel left behind would count as a running AgentPeek and block the next launch.
        parentExit.setEventHandler { exit(0) }
        parentExit.activate()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) ?? NSScreen.main else { exit(1) }
        let content = NSHostingController(
            rootView: Dashboard(model: UsageModel()) { [weak self] in self?.resize(to: $0) })
        let size = content.view.fittingSize
        content.sizingOptions = []
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.contentViewController = content
        let bounds = screen.visibleFrame
        let x = min(max(anchor.x - size.width / 2, bounds.minX + 6), bounds.maxX - size.width - 6)
        let top = min(anchor.y, bounds.maxY) - 3
        panel.setFrame(NSRect(x: x.rounded(), y: top - size.height, width: size.width, height: size.height), display: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil)
        panel.delegate = self
    }

    private func resize(to height: CGFloat) {
        guard panel.isVisible, abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = frame.maxY - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    func windowDidResignKey(_ notification: Notification) { exit(0) }
}

struct Dashboard: View {
    @ObservedObject var model: UsageModel
    let onHeightChange: (CGFloat) -> Void
    @State private var showsSettings = false
    private let gap: CGFloat = 10

    var body: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: gap) {
                if showsSettings {
                    SettingsTile(model: model)
                } else {
                    cards
                }
                HStack(spacing: gap) {
                    if !showsSettings { capsuleButton(model.isChecking ? "Checking…" : "Refresh") { model.check() } }
                    capsuleButton(showsSettings ? "Done" : "Settings") { showsSettings.toggle() }
                    capsuleButton("Quit AgentPeek") { exit(Mode.quitStatus) }
                }
            }
        }
        .padding(gap)
        .frame(width: 350)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            onHeightChange($0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private var cards: some View {
        let services = model.enabled
        if services.isEmpty {
            Text("All agents are off. Turn one on in Settings.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(20)
                .tile()
        }
        ForEach(Array(stride(from: 0, to: services.count, by: 2)), id: \.self) { start in
            HStack(spacing: gap) {
                ForEach(services[start..<min(start + 2, services.count)], id: \.self) { QuotaCard(quota: model.quota($0)) }
            }
        }
    }

    private func capsuleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 14)
                .frame(height: 28)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
    }
}

extension View {
    func tile() -> some View { glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous)) }
}

struct QuotaCard: View {
    let quota: Quota
    private let now = Date.now

    var body: some View {
        let windows = quota.currentWindows(at: now)
        let top = windows.first
        let rings = quota.ringWindows(at: now)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                ring(rings)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(quota.plan ?? "Plan n/a").font(.system(size: 11, weight: .semibold))
                        if let boost {
                            Text(boost.label)
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.accentColor.opacity(0.35), in: Capsule())
                        }
                    }
                    .fixedSize()
                    Grid(alignment: .leading, horizontalSpacing: 4, verticalSpacing: 2) {
                        ForEach(rings.indices, id: \.self) { legend(rings[$0], color: color(rings[$0].usedPercent, inner: $0 == 1)) }
                    }
                    .fixedSize()
                    if let age { small(age).foregroundStyle(.orange) }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Text(top?.usedPercent.percentText ?? "–")
                .font(.system(size: 28, weight: .semibold))
                .monospacedDigit()
            Text(quota.service.name).font(.system(size: 13, weight: .semibold))
            Group {
                small(top.map { "\($0.label) · \((100 - $0.usedPercent).percentText) left" } ?? missing)
                small(top.map(reset) ?? " ")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 172)
        .tile()
        .help(
            (windows.map { "\($0.label): \($0.usedPercent.percentText) used" }
                + (boost.map { ["\($0.label) usage until \(time($0.to))"] } ?? [])).joined(separator: "\n")
        )
        .accessibilityElement(children: .combine)
    }

    private var boost: Boost? { quota.boost.flatMap { $0.isActive(at: now) ? $0 : nil } }

    private var missing: String {
        if !quota.windows.isEmpty { return "Reset, no new data yet" }
        return quota.failed ? "Could not check" : "Checking…"
    }

    private var age: String? {
        guard let seen = quota.observedAt, now.timeIntervalSince(seen) > 3600 else { return nil }
        return "As of \(time(seen, otherDay: .dateTime.day().month()))"
    }

    private func reset(_ window: QuotaWindow) -> String {
        window.resetsAt.map { "Resets \(time($0))" } ?? "No reset time"
    }

    private func legend(_ window: QuotaWindow, color: Color) -> some View {
        GridRow {
            Circle().fill(color).frame(width: 6, height: 6)
            small(window.shortLabel, size: 10)
            small(window.usedPercent.percentText, size: 10).gridColumnAlignment(.trailing)
        }
    }

    private func ring(_ windows: [QuotaWindow]) -> some View {
        ZStack {
            arc(windows.first?.usedPercent ?? 0, inner: false)
            if windows.count > 1 { arc(windows[1].usedPercent, inner: true).padding(6) }
            Image(nsImage: Logo.image(quota.service))
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
        }
        .frame(width: 50, height: 50)
        .accessibilityHidden(true)
    }

    private func arc(_ used: Double, inner: Bool) -> some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.14), lineWidth: 4)
            Circle()
                .trim(from: 0, to: min(max(used / 100, 0), 1))
                .stroke(color(used, inner: inner), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    private func color(_ used: Double, inner: Bool) -> Color {
        LoadLevel(used).warning.map { Color(nsColor: $0) } ?? (inner ? .mint : .accentColor)
    }

    private func small(_ text: String, size: CGFloat = 11) -> Text {
        Text(text).font(.system(size: size)).monospacedDigit().foregroundStyle(.secondary)
    }

    private func time(_ date: Date, otherDay: Date.FormatStyle = .dateTime.day().month().hour().minute()) -> String {
        Calendar.current.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(otherDay)
    }
}
