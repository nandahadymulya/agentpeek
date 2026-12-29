import Foundation

enum Service: String, Codable, CaseIterable {
    case claude, codex, agy, grok

    var name: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .agy: "Gemini"
        case .grok: "Grok"
        }
    }
}

struct QuotaWindow: Codable, Equatable {
    // Set when the limit covers another model group than the service's own.
    var group: String?
    let period: String
    let usedPercent: Double
    let resetsAt: Date?

    var label: String { [group, period].compactMap { $0 }.joined(separator: " ") }
    // Fits beside the ring; the full label is at the bottom of the card.
    var shortLabel: String { period.hasPrefix("Weekly") ? "Weekly" : period }
    var leftPercent: Double { min(max(100 - usedPercent, 0), 100) }
    var isFiveHour: Bool { period == "5-hour" }

    func isCurrent(at now: Date) -> Bool { resetsAt.map { $0 > now } ?? true }
}

// A temporary offer on top of the plan, such as "2x".
struct Boost: Codable {
    let label: String
    let from: Date
    let to: Date

    func isActive(at now: Date) -> Bool { from <= now && now < to }
}

struct Quota: Codable {
    let service: Service
    var plan: String?
    var planCheckedAt: Date?
    var boost: Boost?
    var windows: [QuotaWindow] = []
    var observedAt: Date?
    var failed = false

    // Fullest first: that is the limit you hit next.
    func currentWindows(at now: Date) -> [QuotaWindow] {
        windows.filter { $0.isCurrent(at: now) }.sorted { $0.usedPercent > $1.usedPercent }
    }

    // Long limit first, then the 5-hour one, both from the model group whose limit you hit next.
    func ringWindows(at now: Date) -> [QuotaWindow] {
        let windows = currentWindows(at: now)
        let group = windows.filter { $0.group == windows.first?.group }
        return [group.first { !$0.isFiveHour }, group.first { $0.isFiveHour }].compactMap { $0 }
    }
}

// Holds plan names, percentages and times. Nothing from a login ever gets in here.
struct Snapshot: Codable {
    var quotas: [Quota]
    var checkedAt: Date

    static let folder = URL.cachesDirectory.appending(path: "local.agentpeek.app")
    static let file = folder.appending(path: "usage.json")

    static func load() -> Snapshot? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
    }

    func save() throws {
        try JSONEncoder().encode(self).write(to: Self.file, options: .atomic)
    }

    func isOlder(than seconds: TimeInterval) -> Bool {
        !(0..<seconds).contains(Date.now.timeIntervalSince(checkedAt))
    }

    // Claude's numbers come from a cache, so an old date there means that the check failed.
    static func gotAnswer(_ results: [Service: Quota?], now: Date = .now) -> Bool {
        results.values.contains { $0?.observedAt.map { now.timeIntervalSince($0) < 5 * 60 } ?? false }
    }

    func quota(_ service: Service) -> Quota? { quotas.first { $0.service == service } }

    func only(_ services: [Service]) -> Snapshot {
        Snapshot(quotas: quotas.filter { services.contains($0.service) }, checkedAt: checkedAt)
    }

    func fullest(at now: Date = .now) -> Quota? {
        func used(_ quota: Quota) -> Double { quota.currentWindows(at: now).first?.usedPercent ?? -1 }
        return quotas.max { used($0) < used($1) }
    }

    // A failed check keeps the last good numbers and their date. A service that was not checked stays as it was.
    static func merge(_ fresh: [Service: Quota?], into old: Snapshot?, checkedAt: Date) -> Snapshot {
        let quotas = Service.allCases.compactMap { service -> Quota? in
            guard let result = fresh[service] else { return old?.quota(service) }
            if let result { return result }
            var last = old?.quota(service) ?? Quota(service: service)
            last.failed = true
            return last
        }
        return Snapshot(quotas: quotas, checkedAt: checkedAt)
    }
}

extension Double {
    var percentText: String { "\(Int(rounded()))%" }
}

typealias JSON = [String: Any]

enum Parse {
    static func claude(_ data: Data) -> Quota? {
        guard let root = object(data), let cached = root["cachedUsageUtilization"] as? JSON,
            let usage = cached["utilization"] as? JSON
        else { return nil }
        var windows = [
            ("five_hour", "5-hour"), ("seven_day", "Weekly"), ("seven_day_opus", "Weekly Opus"), ("seven_day_sonnet", "Weekly Sonnet"),
        ].compactMap { key, period -> QuotaWindow? in
            guard let window = usage[key] as? JSON, let used = number(window["utilization"]) else { return nil }
            return QuotaWindow(period: period, usedPercent: used, resetsAt: date(window["resets_at"]))
        }
        for limit in usage["limits"] as? [JSON] ?? [] where limit["kind"] as? String == "weekly_scoped" {
            guard let model = (limit["scope"] as? JSON)?["model"] as? JSON, let name = model["display_name"] as? String,
                let used = number(limit["percent"]), !windows.contains(where: { $0.period == "Weekly \(name)" })
            else { continue }
            windows.append(QuotaWindow(period: "Weekly \(name)", usedPercent: used, resetsAt: date(limit["resets_at"])))
        }
        guard !windows.isEmpty else { return nil }
        let account = root["oauthAccount"] as? JSON
        return Quota(
            service: .claude,
            plan: claudePlan(tier: account?["organizationRateLimitTier"] as? String, type: account?["organizationType"] as? String),
            boost: boost(root["cachedGrowthBookFeatures"] as? JSON),
            windows: windows, observedAt: number(cached["fetchedAtMs"]).map { Date(timeIntervalSince1970: $0 / 1000) })
    }

    // Found by shape, because Claude Code gives each offer a new code name.
    static func boost(_ features: JSON?) -> Boost? {
        (features ?? JSON()).values.compactMap { feature -> Boost? in
            guard let offer = feature as? JSON, let label = offer["label"] as? String, label.last == "x", Int(label.dropLast()) != nil,
                let from = date(offer["from"]), let to = date(offer["to"])
            else { return nil }
            return Boost(label: label, from: from, to: to)
        }.max { $0.to < $1.to }
    }

    static func claudePlan(tier: String?, type: String?) -> String? {
        let words = (tier ?? "").split(separator: "_")
        if words.contains("max") {
            return (["Max"] + words.filter { $0.hasSuffix("x") && $0.first?.isNumber == true }).joined(separator: " ")
        }
        return type.map { $0.replacingOccurrences(of: "claude_", with: "").replacingOccurrences(of: "_", with: " ").capitalized }
    }

    static func codex(_ data: Data, now: Date) -> Quota? {
        guard let result = object(data)?["result"] as? JSON, let limits = result["rateLimits"] as? JSON else { return nil }
        let windows = ["primary", "secondary"].compactMap { key -> QuotaWindow? in
            guard let window = limits[key] as? JSON, let used = number(window["usedPercent"]) else { return nil }
            return QuotaWindow(
                period: period(minutes: number(window["windowDurationMins"])), usedPercent: used, resetsAt: date(window["resetsAt"]))
        }
        guard !windows.isEmpty else { return nil }
        return Quota(service: .codex, plan: (limits["planType"] as? String)?.capitalized, windows: windows, observedAt: now)
    }

    static func agy(_ data: Data, now: Date) -> Quota? {
        guard let command = object(data)?["command"] as? JSON, let usage = command["data"] as? JSON,
            let groups = usage["groups"] as? [JSON]
        else { return nil }
        let windows = groups.enumerated().flatMap { index, group in
            (group["buckets"] as? [JSON] ?? []).compactMap { bucket -> QuotaWindow? in
                guard let left = number(bucket["remaining_fraction"]) else { return nil }
                return QuotaWindow(
                    group: index == 0 ? nil : "Claude/GPT", period: bucket["window"] as? String == "5h" ? "5-hour" : "Weekly",
                    usedPercent: (1 - left) * 100, resetsAt: date(bucket["reset_time"]))
            }
        }
        return windows.isEmpty ? nil : Quota(service: .agy, windows: windows, observedAt: now)
    }

    // `agy usage` leaves the plan out, but the start screen shows it, as in "(Google AI Pro)".
    static func agyPlan(_ screen: Data) -> String? {
        let text = String(decoding: screen, as: UTF8.self).replacing(#/\x{1B}\[[0-9;?<>=]*[A-Za-z]/#, with: "")
        return text.firstMatch(of: #/\(((?:Google|Gemini|Antigravity|Team)[A-Za-z0-9 +]{2,30})\)/#).map { String($0.1) }
    }

    static func grok(_ data: Data, now: Date) -> Quota? {
        guard let usage = object(data), let used = number(usage["usedPercent"]) else { return nil }
        let period = (usage["period"] as? String)?.capitalized ?? "Plan"
        return Quota(
            service: .grok, plan: usage["plan"] as? String,
            windows: [QuotaWindow(period: period, usedPercent: used, resetsAt: date(usage["resetsAt"]))], observedAt: now)
    }

    static func period(minutes: Double?) -> String {
        guard let minutes else { return "Plan" }
        if minutes == 10080 { return "Weekly" }
        return minutes >= 1440 ? "\(Int(minutes / 1440))-day" : "\(Int(minutes / 60))-hour"
    }

    static func object(_ data: Data) -> JSON? { (try? JSONSerialization.jsonObject(with: data)) as? JSON }

    private static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }

    private static func date(_ value: Any?) -> Date? {
        if let seconds = number(value) { return Date(timeIntervalSince1970: seconds) }
        guard let text = value as? String else { return nil }
        return (try? Date(text, strategy: .iso8601))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}
