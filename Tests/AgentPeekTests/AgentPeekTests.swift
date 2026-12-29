import XCTest

@testable import AgentPeek

final class AgentPeekTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    func testClaude() throws {
        let json = """
            {"oauthAccount":{"organizationRateLimitTier":"default_claude_max_5x","organizationType":"claude_max"},
             "cachedUsageUtilization":{"fetchedAtMs":1798000000000,"utilization":{
              "five_hour":{"utilization":34,"resets_at":"2026-12-29T14:10:00+00:00"},
              "seven_day":{"utilization":43,"resets_at":"2027-01-02T00:00:00.123+00:00"},"seven_day_opus":null}}}
            """
        let quota = try XCTUnwrap(Parse.claude(Data(json.utf8)))
        XCTAssertEqual(quota.plan, "Max 5x")
        XCTAssertEqual(quota.windows.map(\.usedPercent), [34, 43])
        XCTAssertTrue(quota.windows.allSatisfy { $0.resetsAt != nil })
        XCTAssertEqual(quota.observedAt, now)
        XCTAssertEqual(quota.currentWindows(at: now).first?.label, "Weekly")
        XCTAssertEqual(Parse.claudePlan(tier: "default_claude_ai", type: "claude_pro"), "Pro")
    }

    func testClaudeModelLimit() throws {
        let json = """
            {"cachedUsageUtilization":{"utilization":{"seven_day":{"utilization":43},"seven_day_opus":null,"limits":[
              {"kind":"session","percent":34,"scope":null},{"kind":"weekly_all","percent":43,"scope":null},
              {"kind":"weekly_scoped","percent":96,"resets_at":"2027-01-02T00:00:00+00:00","scope":{"model":{"id":null,"display_name":"Fable"}}}]}}}
            """
        let quota = try XCTUnwrap(Parse.claude(Data(json.utf8)))
        XCTAssertEqual(quota.windows.map(\.label), ["Weekly", "Weekly Fable"])
        XCTAssertEqual(quota.ringWindows(at: now).map(\.usedPercent), [96])
        XCTAssertNotNil(quota.windows.last?.resetsAt)
    }

    func testBoostEndsByItself() throws {
        let offer: JSON = ["label": "2x", "from": "2026-12-21T19:00:00Z", "to": "2027-01-04T00:00:00Z"]
        let boost = try XCTUnwrap(Parse.boost(["flag": true, "letter": ["from": "2026-12-21T19:00:00Z"], "offer": offer]))
        XCTAssertEqual(boost.label, "2x")
        XCTAssertTrue(boost.isActive(at: boost.to.addingTimeInterval(-1)))
        XCTAssertFalse(boost.isActive(at: boost.to))
        XCTAssertFalse(boost.isActive(at: boost.from.addingTimeInterval(-1)))
        XCTAssertNil(Parse.boost(nil))
    }

    func testCodex() throws {
        let limit = #"{"usedPercent":4,"windowDurationMins":43200,"resetsAt":1800386261}"#
        let json = #"{"id":2,"result":{"rateLimits":{"primary":\#(limit),"secondary":null,"planType":"free"}}}"#
        let output = Data(("{\"id\":1,\"result\":{}}\n" + json + "\n").utf8)
        let quota = try XCTUnwrap(Fetch.reply(in: output).flatMap { Parse.codex($0, now: now) })
        XCTAssertEqual(quota.plan, "Free")
        XCTAssertEqual(quota.windows.map(\.label), ["30-day"])
        XCTAssertEqual(quota.windows.map(\.usedPercent), [4])
        XCTAssertNil(Fetch.reply(in: Data(json.dropLast(5).utf8)))
    }

    func testCodexErrorIsAReply() throws {
        let error = #"{"error":{"code":-32600,"message":"codex account authentication required to read rate limits"},"id":2}"#
        let reply = try XCTUnwrap(Fetch.reply(in: Data(("{\"id\":1,\"result\":{}}\n" + error + "\n").utf8)))
        XCTAssertNil(Parse.codex(reply, now: now))
    }

    func testAgyTurnsRemainingIntoUsedAndSkipsUnknown() throws {
        let json = """
            {"command":{"data":{"groups":[{"buckets":[{"window":"weekly","remaining_fraction":0.75,"reset_time":"2027-01-05T12:51:24Z"},{"window":"5h"}]},
            {"buckets":[{"window":"5h","remaining_fraction":1}]}]}}}
            """
        let quota = try XCTUnwrap(Parse.agy(Data(json.utf8), now: now))
        XCTAssertNil(quota.plan)
        XCTAssertEqual(quota.windows.map(\.label), ["Weekly", "Claude/GPT 5-hour"])
        XCTAssertEqual(quota.windows.map(\.usedPercent), [25, 0])
    }

    func testAgyPlanComesFromTheStartScreen() {
        XCTAssertEqual(Parse.agyPlan(Data("Neon\r\n\u{1B}[2m(Google \u{1B}[1mAI Pro)\u{1B}[0m".utf8)), "Google AI Pro")
        XCTAssertNil(Parse.agyPlan(Data("Do you trust this folder? (shift+tab to cycle) (Google AI".utf8)))
    }

    func testGrok() throws {
        let json = #"{"status":"ok","plan":"Premium","period":"weekly","usedPercent":0.0,"resetsAt":"2026-12-30T10:10:30Z"}"#
        let quota = try XCTUnwrap(Parse.grok(Data(json.utf8), now: now))
        XCTAssertEqual(quota.plan, "Premium")
        XCTAssertEqual(quota.windows.first?.label, "Weekly")
        XCTAssertNil(Parse.grok(Data("Error: timed out".utf8), now: now))
    }

    func testExpiredWindowsDoNotCount() {
        let old = QuotaWindow(period: "5-hour", usedPercent: 91, resetsAt: now.addingTimeInterval(-1))
        let live = QuotaWindow(period: "Weekly", usedPercent: 20, resetsAt: now.addingTimeInterval(60))
        let snapshot = Snapshot(quotas: [Quota(service: .codex, windows: [old, live])], checkedAt: now)
        XCTAssertEqual(snapshot.fullest(at: now)?.currentWindows(at: now), [live])
    }

    func testRingsPairLongAndShortLimitsOfOneGroup() {
        func window(_ period: String, _ used: Double, group: String? = nil) -> QuotaWindow {
            QuotaWindow(group: group, period: period, usedPercent: used, resetsAt: nil)
        }
        func rings(_ windows: QuotaWindow...) -> [String] { Quota(service: .agy, windows: windows).ringWindows(at: now).map(\.label) }
        XCTAssertEqual(rings(window("5-hour", 60), window("Weekly", 20)), ["Weekly", "5-hour"])
        XCTAssertEqual(
            rings(
                window("Weekly", 5), window("5-hour", 9), window("Weekly", 40, group: "Claude/GPT"),
                window("5-hour", 0, group: "Claude/GPT")),
            ["Claude/GPT Weekly", "Claude/GPT 5-hour"])
        XCTAssertEqual(rings(window("30-day", 4)), ["30-day"])
        XCTAssertEqual(window("5-hour", 0, group: "Claude/GPT").shortLabel, "5-hour")
        XCTAssertEqual(window("Weekly Opus", 0).shortLabel, "Weekly")
        XCTAssertEqual(rings(window("25-hour", 4)), ["25-hour"])
        XCTAssertFalse(window("25-hour", 4).isFiveHour)
    }

    // A template image takes the menu bar's color, so only a nearly used up limit may opt out.
    @MainActor func testIconIsColoredOnlyWhenNearlyUsedUp() {
        XCTAssertTrue(MenuBarApp.icon([]).isTemplate)
        XCTAssertTrue(MenuBarApp.icon([57, 64]).isTemplate)
        XCTAssertFalse(MenuBarApp.icon([57, 10]).isTemplate)
        XCTAssertFalse(MenuBarApp.icon([0]).isTemplate)
    }

    @MainActor func testIconRingShrinksAsTheLimitIsUsed() throws {
        func ink(_ rings: [Double]) throws -> Double {
            let bitmap = try XCTUnwrap(MenuBarApp.icon(rings).tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
            let pixels = (0..<bitmap.pixelsWide).flatMap { x in (0..<bitmap.pixelsHigh).map { bitmap.colorAt(x: x, y: $0) } }
            return pixels.reduce(0) { $0 + Double($1?.alphaComponent ?? 0) }
        }
        XCTAssertGreaterThan(try ink([100]), try ink([50]))
        XCTAssertGreaterThan(try ink([50]), try ink([10]))
        XCTAssertGreaterThan(try ink([10]), try ink([]))
        XCTAssertGreaterThan(try ink([0]), try ink([]) * 2)
        XCTAssertEqual(try ink([0.4]), try ink([0]), accuracy: 0.01)
    }

    func testLeftIsTheRestAndStaysInRange() {
        func left(_ used: Double) -> Double { QuotaWindow(period: "Weekly", usedPercent: used, resetsAt: nil).leftPercent }
        XCTAssertEqual([0, 43, 100, 104].map(left), [100, 57, 0, 0])
        XCTAssertEqual([16, 15, 6, 5, 0].map { LoadLevel(left: $0) }, [.normal, .high, .high, .critical, .critical])
        XCTAssertEqual([15.6, 15.4, 5.6, 5.4].map { LoadLevel(left: $0) }, [.normal, .high, .high, .critical])
    }

    func testAgentsTurnOffOneByOne() throws {
        let name = "agentpeek-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: defaults)
        XCTAssertEqual(settings.enabled, Service.allCases)
        settings.set(.claude, on: false)
        XCTAssertEqual(settings.enabled, [.codex, .agy, .grok])

        func quota(_ service: Service, _ used: Double) -> Quota {
            Quota(service: service, windows: [QuotaWindow(period: "Weekly", usedPercent: used, resetsAt: nil)])
        }
        let snapshot = Snapshot(quotas: [quota(.claude, 90), quota(.codex, 4)], checkedAt: now)
        XCTAssertEqual(snapshot.only(settings.enabled).fullest(at: now)?.service, .codex)
        settings.set(.claude, on: true)
        XCTAssertEqual(snapshot.only(settings.enabled).fullest(at: now)?.service, .claude)
    }

    func testFailedCheckKeepsLastNumbers() {
        let good = Quota(service: .grok, plan: "Premium", observedAt: now)
        let old = Snapshot(quotas: [good], checkedAt: now)
        let failed: Quota? = nil
        let merged = Snapshot.merge([.claude: failed, .grok: failed], into: old, checkedAt: now.addingTimeInterval(60))
        XCTAssertEqual(merged.quotas.map(\.service), [.claude, .grok])
        XCTAssertEqual(merged.quota(.grok)?.plan, "Premium")
        XCTAssertEqual(merged.quota(.grok)?.observedAt, now)
        XCTAssertTrue(merged.quotas.allSatisfy(\.failed))
    }

    func testOnlyAFreshAnswerCounts() {
        let failed: Quota? = nil
        let cached = Quota(service: .claude, observedAt: now.addingTimeInterval(-3600))
        XCTAssertFalse(Snapshot.gotAnswer([.claude: cached, .codex: failed], now: now))
        XCTAssertTrue(Snapshot.gotAnswer([.claude: cached, .grok: Quota(service: .grok, observedAt: now)], now: now))
    }

    func testFindsToolsFromNvmNewestFirst() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "agentpeek-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        for version in ["v9.1.0", "v24.2.0"] {
            try FileManager.default.createDirectory(
                at: home.appending(path: ".nvm/versions/node/\(version)/bin"), withIntermediateDirectories: true)
        }
        let node = "\(home.path)/.nvm/versions/node"
        XCTAssertEqual(Array(Fetch.folders(home: home.path).suffix(2)), ["\(node)/v24.2.0/bin", "\(node)/v9.1.0/bin"])
    }

    func testServiceThatWasNotCheckedStaysAsItWas() {
        let old = Snapshot(quotas: [Quota(service: .grok, plan: "Premium", observedAt: now)], checkedAt: now)
        let merged = Snapshot.merge([.codex: Quota(service: .codex, plan: "Free")], into: old, checkedAt: now)
        XCTAssertEqual(merged.quotas.map(\.plan), ["Free", "Premium"])
        XCTAssertFalse(merged.quotas.contains(where: \.failed))
    }

    func testEveryServiceHasALogo() {
        for service in Service.allCases {
            let image = Logo.image(service)
            XCTAssertTrue(image.isTemplate)
            XCTAssertGreaterThan(image.size.width, 0, service.name)
        }
    }

    func testMissingToolIsNotAnError() {
        XCTAssertNil(Fetch.ask("no-such-tool-here", []))
    }
}
