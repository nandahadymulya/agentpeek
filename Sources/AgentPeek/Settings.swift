import ServiceManagement
import SwiftUI

// All three processes read these, so a switch in the panel also stops the checks.
struct Settings {
    var defaults = UserDefaults.standard

    var enabled: [Service] { Service.allCases.filter(isOn) }

    func isOn(_ service: Service) -> Bool { !defaults.bool(forKey: key(service)) }

    func set(_ service: Service, on: Bool) { defaults.set(!on, forKey: key(service)) }

    // On from the first launch, and never again after that, so turning it off lasts.
    func turnOnLoginItemOnce() {
        guard !defaults.bool(forKey: "loginItemOffered") else { return }
        defaults.set(true, forKey: "loginItemOffered")
        do { try SMAppService.mainApp.register() } catch { NSLog("AgentPeek could not add its login item: \(error)") }
    }

    private func key(_ service: Service) -> String { "off.\(service.rawValue)" }
}

@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var isOn = SMAppService.mainApp.status == .enabled

    func set(_ on: Bool) {
        let service = SMAppService.mainApp
        do {
            if on { try service.register() } else { try service.unregister() }
        } catch {
            NSLog("AgentPeek could not change its login item: \(error)")
        }
        isOn = service.status == .enabled
        // macOS keeps an item off that was once turned off in System Settings.
        if on && !isOn { SMAppService.openSystemSettingsLoginItems() }
    }
}

struct SettingsTile: View {
    @ObservedObject var model: UsageModel
    @StateObject private var loginItem = LoginItem()

    var body: some View {
        VStack(spacing: 14) {
            row("Open at Login", icon: Image(systemName: "power"), isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }))
            Divider()
            ForEach(Service.allCases, id: \.self) { service in
                row(
                    service.name, icon: Image(nsImage: Logo.image(service)),
                    isOn: Binding(get: { model.enabled.contains(service) }, set: { model.set(service, on: $0) }))
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(14)
        .tile()
    }

    private func row(_ title: String, icon: Image, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                icon.resizable().scaledToFit().frame(width: 15, height: 15).accessibilityHidden(true)
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
