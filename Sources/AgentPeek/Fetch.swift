import Foundation

// Asks each tool for its own usage. The tools handle their logins, so AgentPeek never sees a token.
enum Fetch {
    // With no services it checks every one that is on.
    static func run(_ services: [Service]) {
        try? FileManager.default.createDirectory(at: Snapshot.folder, withIntermediateDirectories: true)
        // Waits for a check that is already running, so whoever started this one gets the numbers it asked for.
        let lock = open(Snapshot.folder.path, O_RDONLY)
        guard lock >= 0, flock(lock, LOCK_EX) == 0 else { return }
        defer { close(lock) }
        alarm(60)

        let enabled = Settings().enabled
        let checked = services.isEmpty ? enabled : enabled.filter(services.contains)
        let old = Snapshot.load()?.only(enabled)
        var results: [Service: Quota?] = [:]
        let guardResults = NSLock()
        DispatchQueue.concurrentPerform(iterations: checked.count) { index in
            let quota = read(checked[index], last: old?.quota(checked[index]))
            guardResults.withLock { results[checked[index]] = .some(quota) }
        }
        let checkedAt = services.isEmpty && Snapshot.gotAnswer(results) ? .now : old?.checkedAt ?? .distantPast
        try? Snapshot.merge(results, into: old, checkedAt: checkedAt).save()
    }

    static func read(_ service: Service, last: Quota?) -> Quota? {
        switch service {
        case .claude:
            let cached = claudeCache()
            if let seen = cached?.observedAt, Date.now.timeIntervalSince(seen) < 5 * 60 { return cached }
            // Makes Claude Code update its own cache, without a model turn.
            _ = ask("claude", ["-p", "/usage", "--no-session-persistence"])
            return claudeCache() ?? cached
        case .codex:
            let requests = """
                {"id":1,"method":"initialize","params":{"clientInfo":{"name":"agentpeek","version":"1"}}}
                {"method":"initialized"}
                {"id":2,"method":"account/rateLimits/read"}

                """
            let output = ask("codex", ["app-server"], input: requests) { reply(in: $0) != nil }
            return output.flatMap(reply).flatMap { Parse.codex($0, now: .now) }
        case .agy:
            guard var quota = ask("agy", ["usage", "--json"]).flatMap({ Parse.agy($0, now: .now) }) else { return nil }
            quota.plan = last?.plan
            quota.planCheckedAt = last?.planCheckedAt
            let wait: TimeInterval = quota.plan == nil ? 3600 : 24 * 3600
            if quota.planCheckedAt.map({ Date.now.timeIntervalSince($0) > wait }) ?? true {
                quota.plan = agyPlan() ?? quota.plan
                quota.planCheckedAt = .now
            }
            return quota
        case .grok:
            return ask("grok", ["usage", "--json"]).flatMap { Parse.grok($0, now: .now) }
        }
    }

    // Opens the start screen and closes it again. It types nothing, so no prompt is sent and no question is answered.
    static func agyPlan() -> String? {
        var main: Int32 = -1
        var side: Int32 = -1
        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard let path = find("agy"), openpty(&main, &side, nil, nil, &size) == 0 else { return nil }
        let screen = FileHandle(fileDescriptor: main, closeOnDealloc: true)
        let terminal = FileHandle(fileDescriptor: side, closeOnDealloc: true)
        let process = tool(path, [])
        // Agy only opens in a folder you trust; home is the likeliest one.
        process.currentDirectoryURL = .homeDirectory
        process.environment?["TERM"] = "xterm-256color"
        process.standardInput = terminal
        process.standardOutput = terminal
        process.standardError = terminal
        guard (try? process.run()) != nil else { return nil }
        defer { stop(process) }
        return read(screen, limit: 15) { Parse.agyPlan($0) != nil }.flatMap(Parse.agyPlan)
    }

    private static func claudeCache() -> Quota? {
        let file = URL.homeDirectory.appending(path: ".claude.json")
        return (try? Data(contentsOf: file)).flatMap(Parse.claude)
    }

    static func reply(in output: Data) -> Data? {
        output.split(separator: UInt8(ascii: "\n")).first {
            Parse.object(Data($0))?["id"] as? Int == 2
        }.map { Data($0) }
    }

    static func ask(_ name: String, _ arguments: [String], input: String? = nil, isDone: (Data) -> Bool = { _ in false }) -> Data? {
        guard let path = find(name) else { return nil }
        let process = tool(path, arguments)
        let stdout = Pipe()
        let stdin = Pipe()
        process.standardInput = input == nil ? FileHandle.nullDevice : stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        defer { stop(process) }
        if let input {
            _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        }
        return read(stdout.fileHandleForReading, limit: 30, isDone: isDone)
    }

    private static let folders = folders(home: URL.homeDirectory.path)

    static func folders(home: String) -> [String] {
        let nvm = "\(home)/.nvm/versions/node"
        let versions = ((try? FileManager.default.contentsOfDirectory(atPath: nvm)) ?? [])
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.grok/bin"]
            + [".bun/bin", ".npm-global/bin", ".volta/bin"].map { "\(home)/\($0)" } + versions.map { "\(nvm)/\($0)/bin" }
    }

    private static func find(_ name: String) -> String? {
        folders.map { "\($0)/\(name)" }.first(where: FileManager.default.isExecutableFile)
    }

    private static func tool(_ path: String, _ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.currentDirectoryURL = Snapshot.folder
        // Its own folder goes first, so a tool from npm runs with the Node it was installed for.
        let own = URL(fileURLWithPath: path).deletingLastPathComponent().path
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["PATH": ([own] + folders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")]) { $1 }
        return process
    }

    private static func stop(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        for _ in 0..<20 where process.isRunning { usleep(100_000) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }

    // Stops at the end of output, when `isDone` says so, or at the time limit.
    private static func read(_ source: FileHandle, limit: TimeInterval, isDone: (Data) -> Bool) -> Data? {
        let deadline = Date.now.addingTimeInterval(limit)
        var output = Data()
        while !isDone(output) {
            var descriptor = pollfd(fd: source.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let left = deadline.timeIntervalSinceNow
            guard left > 0, poll(&descriptor, 1, Int32(left * 1000)) > 0 else { return nil }
            // Lets output pile up, so a busy screen is not parsed once per tiny chunk.
            usleep(50_000)
            var chunk = [UInt8](repeating: 0, count: 65536)
            let count = Darwin.read(source.fileDescriptor, &chunk, chunk.count)
            if count <= 0 { break }
            output.append(contentsOf: chunk[..<count])
        }
        return output
    }
}
