import AppKit
import Foundation

/// 自定义启动项定义:用户自定义的命令行
struct CustomItemDefinition: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var command: String
    var workdir: String?
    var autoRestart: Bool
    /// 应用启动时自动运行该服务
    var autoStart: Bool

    private enum CodingKeys: String, CodingKey {
        case id, name, command, workdir, autoRestart, autoStart
    }

    init(id: String, name: String, command: String, workdir: String?, autoRestart: Bool, autoStart: Bool = false) {
        self.id = id
        self.name = name
        self.command = command
        self.workdir = workdir
        self.autoRestart = autoRestart
        self.autoStart = autoStart
    }

    /// 兼容旧版存档:缺失字段取默认值
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        command = try c.decode(String.self, forKey: .command)
        workdir = try c.decodeIfPresent(String.self, forKey: .workdir)
        autoRestart = try c.decodeIfPresent(Bool.self, forKey: .autoRestart) ?? false
        autoStart = try c.decodeIfPresent(Bool.self, forKey: .autoStart) ?? false
    }
}

enum CustomError: Error, LocalizedError {
    case emptyCommand
    case notFound

    var errorDescription: String? {
        switch self {
        case .emptyCommand: return "命令行不能为空"
        case .notFound: return "自定义启动项不存在"
        }
    }
}

/// 简单 shell 风格分词:支持单/双引号包裹的参数,不支持管道与重定向
enum ShellTokenizer {
    static func split(_ input: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var hasToken = false
        var quote: Character? = nil
        for ch in input {
            if let q = quote {
                if ch == q {
                    quote = nil
                } else {
                    current.append(ch)
                }
            } else if ch == "'" || ch == "\"" {
                quote = ch
                hasToken = true
            } else if ch == " " || ch == "\t" {
                if hasToken {
                    tokens.append(current)
                    current = ""
                    hasToken = false
                }
            } else {
                current.append(ch)
                hasToken = true
            }
        }
        if hasToken { tokens.append(current) }
        return tokens
    }
}

/// 自定义命令进程管理器:跟踪子进程、日志文件与自动重启;定义持久化到 Application Support
actor CustomCommandManager {
    /// 自动重启次数上限,超过后停止重启并记为错误,避免崩溃循环
    static let maxRelaunches = 5

    /// 构建自定义命令的运行环境:在继承环境的基础上,把常见工具目录前置到 PATH,
    /// 保证 Homebrew / 用户本地安装的工具(hugo、node 等)能被 env 解析到
    static func commandEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        let extra = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:\(home)/.local/bin"
        let current = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = extra + ":" + current
        env["HOME"] = home
        return env
    }

    private(set) var definitions: [CustomItemDefinition] = []
    private var running: [String: Process] = [:]
    private var lastExitCode: [String: Int] = [:]
    private var stoppedIntentionally: Set<String> = []
    private var relaunchCount: [String: Int] = [:]
    private var didLoad = false
    /// 应用重启后接管的孤儿进程(id → pid)
    private var adopted: [String: pid_t] = [:]
    /// 持久化的运行中进程 pid(id → pid),用于重启后状态恢复
    private var runningPids: [String: Int] = [:]
    /// 每个运行中进程的日志句柄,退出时关闭,避免文件描述符泄漏
    private var logHandles: [String: FileHandle] = [:]
    /// 日志轮转阈值:超过 10MB 时归档为 .log.1 并新开文件
    static let logRotateThreshold = 10 * 1024 * 1024

    private let fileManager = FileManager.default

    private var appSupportDir: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("BrewBar", isDirectory: true)
    }
    private var storeURL: URL { appSupportDir.appendingPathComponent("custom-items.json") }
    private var runningPidsURL: URL { appSupportDir.appendingPathComponent("running-pids.json") }
    private var logDir: URL { appSupportDir.appendingPathComponent("logs", isDirectory: true) }

    func fetch() async throws -> [ManagedItem] {
        ensureLoaded()
        return definitions.map { definition in
            ManagedItem(
                custom: definition,
                isRunning: isRunning(definition.id),
                lastExitCode: lastExitCode[definition.id]
            )
        }
    }

    /// 应用启动时自动运行所有 autoStart 服务
    func startAutoStartItems() async {
        ensureLoaded()
        for definition in definitions where definition.autoStart {
            try? await start(definition)
        }
    }

    func control(_ item: ManagedItem, action: ServiceAction) async throws {
        ensureLoaded()
        guard let definition = definitions.first(where: { $0.id == item.id }) else {
            throw CustomError.notFound
        }
        switch action {
        case .start:
            try await start(definition)
        case .stop:
            await stop(definition.id)
        case .restart:
            await stop(definition.id)
            try await start(definition)
        }
    }

    func openLogs(_ item: ManagedItem) async {
        ensureLogDir()
        let url = logURL(for: item.name)
        if !fileManager.fileExists(atPath: url.path) {
            fileManager.createFile(atPath: url.path, contents: Data())
        }
        NSWorkspace.shared.open(url)
    }

    func add(_ definition: CustomItemDefinition) {
        ensureLoaded()
        definitions.append(definition)
        save()
    }

    func update(_ definition: CustomItemDefinition) {
        ensureLoaded()
        guard let index = definitions.firstIndex(where: { $0.id == definition.id }) else { return }
        definitions[index] = definition
        save()
    }

    func delete(id: String) {
        ensureLoaded()
        Task { await stop(id) }
        definitions.removeAll { $0.id == id }
        save()
    }

    func definition(id: String) -> CustomItemDefinition? {
        ensureLoaded()
        return definitions.first { $0.id == id }
    }

    // MARK: 私有

    private func ensureLoaded() {
        guard !didLoad else { return }
        didLoad = true
        if let data = try? Data(contentsOf: storeURL),
           let decoded = try? JSONDecoder().decode([CustomItemDefinition].self, from: data) {
            definitions = decoded
        }
        loadRunningPids()
        reattach()
    }

    private func loadRunningPids() {
        guard let data = try? Data(contentsOf: runningPidsURL),
              let decoded = try? JSONDecoder().decode([String: Int].self, from: data) else { return }
        runningPids = decoded
    }

    private func saveRunningPids() {
        guard let data = try? JSONEncoder().encode(runningPids) else { return }
        try? data.write(to: runningPidsURL, options: .atomic)
    }

    /// 应用重启后,检测上次运行遗留的进程是否存活并接管
    private func reattach() {
        var valid: [String: Int] = [:]
        for definition in definitions {
            if let pid = runningPids[definition.id], kill(pid_t(pid), 0) == 0 {
                adopted[definition.id] = pid_t(pid)
                valid[definition.id] = pid
            }
        }
        runningPids = valid
        saveRunningPids()
    }

    /// 是否运行中:本应用拉起的进程,或接管的存活孤儿进程
    private func isRunning(_ id: String) -> Bool {
        if running[id] != nil { return true }
        if let pid = adopted[id] {
            if kill(pid, 0) == 0 { return true }
            adopted[id] = nil
            runningPids[id] = nil
            saveRunningPids()
        }
        return false
    }

    private func save() {
        try? fileManager.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(definitions) else { return }
        try? data.write(to: storeURL, options: .atomic)
    }

    private func ensureLogDir() {
        try? fileManager.createDirectory(at: logDir, withIntermediateDirectories: true)
    }

    private func logURL(for name: String) -> URL {
        let safe = name.map { ch in
            ch.isLetter || ch.isNumber || ch == "-" || ch == "_" || ch == "." ? String(ch) : "_"
        }.joined()
        return logDir.appendingPathComponent("\(safe).log")
    }

    private func start(_ definition: CustomItemDefinition) async throws {
        guard !isRunning(definition.id) else { return }
        let argv = ShellTokenizer.split(definition.command)
        guard !argv.isEmpty else { throw CustomError.emptyCommand }

        ensureLogDir()
        let logURL = logURL(for: definition.name)
        rotateLogIfNeeded(logURL)
        let handle = try FileHandle(forWritingTo: logURL)
        handle.seekToEndOfFile()
        logHandles[definition.id] = handle

        let process = Process()
        // 经 /usr/bin/env 解析 PATH,命令行以参数数组传入,不经过 shell
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = argv
        // GUI 应用经 launchd 启动时 PATH 只有系统默认目录,需补齐常见工具目录,
        // 否则 env 找不到 hugo / node 等 Homebrew 安装的工具
        process.environment = Self.commandEnvironment()
        if let workdir = definition.workdir, !workdir.isEmpty {
            process.currentDirectoryURL = URL(fileURLWithPath: workdir)
        }
        process.standardOutput = handle
        process.standardError = handle

        let id = definition.id
        process.terminationHandler = { [weak self] proc in
            let code = Int(proc.terminationStatus)
            Task { await self?.handleExit(id, exitCode: code) }
        }

        try process.run()
        running[id] = process
        runningPids[id] = Int(process.processIdentifier)
        saveRunningPids()
        lastExitCode[id] = nil
        stoppedIntentionally.remove(id)
        relaunchCount[id] = 0
    }

    /// 手动停止:SIGTERM 后最多等 3 秒优雅退出,否则 SIGKILL;不触发自动重启
    private func stop(_ id: String) async {
        stoppedIntentionally.insert(id)
        // 接管的孤儿进程:直接按 pid 停止
        if running[id] == nil, let pid = adopted[id] {
            kill(pid, SIGTERM)
            let deadline = Date().addingTimeInterval(3)
            while kill(pid, 0) == 0 && Date() < deadline {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            if kill(pid, 0) == 0 {
                kill(pid, SIGKILL)
            }
            adopted[id] = nil
            runningPids[id] = nil
            saveRunningPids()
            lastExitCode[id] = nil
            return
        }
        guard let process = running[id] else {
            lastExitCode[id] = nil
            return
        }
        process.terminate()
        let deadline = Date().addingTimeInterval(3)
        while running[id] != nil && Date() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        if running[id] != nil {
            kill(process.processIdentifier, SIGKILL)
        }
    }

    /// 进程退出:记录退出码;若开启自动重启且非手动停止,2 秒后重启(有次数上限)
    private func handleExit(_ id: String, exitCode: Int) {
        running[id] = nil
        runningPids[id] = nil
        saveRunningPids()
        logHandles[id]?.closeFile()
        logHandles[id] = nil
        if stoppedIntentionally.contains(id) {
            // 手动停止:不记错误码,状态回到已停止
            lastExitCode[id] = nil
            return
        }
        lastExitCode[id] = exitCode
        guard let definition = definitions.first(where: { $0.id == id }),
              definition.autoRestart,
              !stoppedIntentionally.contains(id) else { return }
        let count = (relaunchCount[id] ?? 0) + 1
        relaunchCount[id] = count
        guard count <= Self.maxRelaunches else { return }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !stoppedIntentionally.contains(id), running[id] == nil,
                  let definition = definitions.first(where: { $0.id == id }) else { return }
            try? await start(definition)
        }
    }

    /// 日志超过阈值时轮转:旧的归档为 .log.1(覆盖上一次归档),新开空文件
    private func rotateLogIfNeeded(_ url: URL) {
        if !fileManager.fileExists(atPath: url.path) {
            fileManager.createFile(atPath: url.path, contents: Data())
            return
        }
        guard let size = (try? fileManager.attributesOfItem(atPath: url.path))?[.size] as? Int,
              size > Self.logRotateThreshold else { return }
        let rotated = url.appendingPathExtension("1")
        try? fileManager.removeItem(at: rotated)
        try? fileManager.moveItem(at: url, to: rotated)
        fileManager.createFile(atPath: url.path, contents: Data())
    }
}
