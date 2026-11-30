// 应用更新：检查官网版本清单、下载安装包、交给系统的 installer。
//
// 检查优先读 https://mytype.yxxbc.bid/releases/latest.json（里面有版本号和白话文更新内容），
// 读不到再退回 GitHub 的 /releases/latest 302，只看跳到哪个 /releases/tag/<tag>，不请求 api.github.com。
// 下载也优先走官网短链 /dl/<tag>/...，失败再直连 GitHub Release；两条路都按 SHA256SUMS 校验。
// 安装用 /usr/sbin/installer -target CurrentUserHomeDirectory：和 install.sh 一样只装给当前用户，
// 不要管理员密码。pkg 的 preinstall 会停掉正在跑的 MyType，postinstall 重新登记、切回来，
// 如果发现 App 写的「更新后回来」标记，还会把设置窗口重新打开。

import AppKit
import Foundation

struct UpdateError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct UpdateRelease: Equatable {
    let tag: String
    let version: String
    var changelog: [String] = []
    var package: String { Update.packageName(version: version) }
    var page: String { Update.releasePage(tag: tag) }
    var downloadPage: String { Update.changelogPage }
}

/// 菜单、设置窗口共用的「发布页上有什么」：存在 UserDefaults 里，输入法进程和设置进程都能读。
enum UpdateState {
    static var known: UpdateRelease? {
        let defaults = UserDefaults.standard
        guard let tag = defaults.string(forKey: Updater.knownTagKey),
              let version = defaults.string(forKey: Updater.knownVersionKey), !tag.isEmpty, !version.isEmpty else {
            return nil
        }
        return UpdateRelease(tag: tag, version: version)
    }

    /// 比现在的新才留；发布页还没更新时把旧的记下来。
    static func note(_ release: UpdateRelease, current: String) {
        let defaults = UserDefaults.standard
        if Update.isNewer(release.version, than: current) {
            defaults.set(release.tag, forKey: Updater.knownTagKey)
            defaults.set(release.version, forKey: Updater.knownVersionKey)
        } else {
            defaults.removeObject(forKey: Updater.knownTagKey)
            defaults.removeObject(forKey: Updater.knownVersionKey)
        }
    }

    static func available(current: String) -> UpdateRelease? {
        guard let known, Update.isNewer(known.version, than: current) else { return nil }
        return known
    }
}

final class Updater {
    static let shared = Updater()
    static let checkedAtKey = "MyTypeUpdateCheckedAt"
    static let knownTagKey = "MyTypeKnownUpdateTag"
    static let knownVersionKey = "MyTypeKnownUpdateVersion"
    /// 自动检查最多一天一次（和设置里「关于」页写的一样）
    static let checkInterval: TimeInterval = 24 * 60 * 60

    private init() {}

    // MARK: 检查

    /// 问官网清单（读不到就退回 GitHub 发布页）：回调在主线程。
    func checkLatest(completion: @escaping (Result<UpdateRelease, Error>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try self.fetchLatest() }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// 启动后在后台查一次，最多一天一次；有新版本记下来，输入法菜单和设置窗口会看到。
    /// 只在输入法进程（main.swift）里调，命令行工具和测试不联网。
    func checkAutomatically(current: String) {
        guard MyTypeConfig.load(path: AppState.shared.configPath).checkUpdate else { return }
        let last = UserDefaults.standard.object(forKey: Updater.checkedAtKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) >= Updater.checkInterval else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            self.checkLatest { result in
                if case .success(let release) = result {
                    UserDefaults.standard.set(Date(), forKey: Updater.checkedAtKey)
                    UpdateState.note(release, current: current)
                }
            }
        }
    }

    /// 测试时可以指到本机的假发布页（MYTYPE_UPDATE_LATEST_URL）；平时是 GitHub 的 /releases/latest。
    private var latestURL: URL {
        let override = ProcessInfo.processInfo.environment["MYTYPE_UPDATE_LATEST_URL"] ?? ""
        return URL(string: override.isEmpty ? Update.latestPage : override)!
    }

    /// 测试时可以指到本机的假清单（MYTYPE_UPDATE_MANIFEST_URL）；平时是官网的 latest.json。
    private var manifestURL: URL {
        let override = ProcessInfo.processInfo.environment["MYTYPE_UPDATE_MANIFEST_URL"] ?? ""
        return URL(string: override.isEmpty ? Update.manifestURL : override)!
    }

    /// 测试时把资产目录指到本机（MYTYPE_UPDATE_BASE_URL）；平时走官网短链，失败再直连 GitHub。
    private var downloadBase: String? {
        let override = (ProcessInfo.processInfo.environment["MYTYPE_UPDATE_BASE_URL"] ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return override.isEmpty ? nil : override
    }

    private func fetchLatest() throws -> UpdateRelease {
        if let release = try? fetchManifest() { return release }
        return try fetchRedirect()
    }

    /// 官网清单：版本、tag、白话文 changelog。字段不全或不像版本就抛错，交给 GitHub 302 兜底。
    private func fetchManifest() throws -> UpdateRelease {
        let data = try HTTP.get(manifestURL, timeout: 12)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = (object["tag"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !tag.isEmpty else {
            throw UpdateError("官网清单里没有版本号")
        }
        let version = (object["version"] as? String) ?? Update.version(fromTag: tag)
        guard let version, Update.isVersion(version), Update.version(fromTag: tag) != nil else {
            throw UpdateError("官网清单里的版本号不对")
        }
        let changelog = (object["changelog"] as? [String] ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return UpdateRelease(tag: tag, version: version, changelog: Array(changelog.prefix(12)))
    }

    /// 跟着 /releases/latest 的 302：等到地址里有 /releases/tag/<tag> 就停，不下载发布页。
    private func fetchRedirect() throws -> UpdateRelease {
        let probe = RedirectProbe()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: probe, delegateQueue: nil)
        var request = URLRequest(url: latestURL)
        request.setValue("MyType/\(appVersion)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request).resume()
        probe.wait()
        session.finishTasksAndInvalidate()
        if let failure = probe.failure { throw failure }
        guard let url = probe.location, let tag = Update.tag(fromURL: url.absoluteString),
              let version = Update.version(fromTag: tag) else {
            throw UpdateError("发布页上没有找到版本号（连不上 GitHub？）")
        }
        return UpdateRelease(tag: tag, version: version)
    }

    // MARK: 下载

    /// 下载 pkg 并按同一版本的 SHA256SUMS 校验，返回临时文件。调用方负责删。
    /// 先走官网短链（中国大陆可直连），失败再直连 GitHub。
    func download(_ release: UpdateRelease, progress: @escaping (Int64, Int64) -> Void) throws -> URL {
        var attempts: [(URL, URL)] = []
        if let base = downloadBase, let dir = URL(string: base) {
            attempts.append((dir.appendingPathComponent(release.package),
                             dir.appendingPathComponent(Update.checksumFile)))
        } else {
            if let package = URL(string: Update.packageDownloadURL(tag: release.tag, version: release.version)),
               let sums = URL(string: Update.checksumsDownloadURL(tag: release.tag)) {
                attempts.append((package, sums))
            }
            if let package = URL(string: Update.packageURL(tag: release.tag, version: release.version)),
               let sums = URL(string: Update.checksumsURL(tag: release.tag)) {
                attempts.append((package, sums))
            }
        }
        guard !attempts.isEmpty else { throw UpdateError("发布页上的地址不对") }

        var lastError: Error?
        for (packageURL, sumsURL) in attempts {
            do {
                return try download(packageURL, sumsURL: sumsURL, release: release, progress: progress)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? UpdateError("下载失败，请稍后再试")
    }

    private func download(_ packageURL: URL, sumsURL: URL, release: UpdateRelease,
                          progress: @escaping (Int64, Int64) -> Void) throws -> URL {
        let sumsText = try HTTP.text(sumsURL)
        let expected: String
        switch LexiconPack.checksums(sumsText, wanted: [release.package]) {
        case .success(let sums): expected = sums[release.package]!
        case .failure(let error): throw error
        }
        let file = try DownloadTask(url: packageURL, progress: progress).run()
        let digest = try FileHash.sha256(of: file)
        guard digest == expected else {
            try? FileManager.default.removeItem(at: file)
            throw UpdateError("\(release.package) 校验和不对，可能没下完整，请重试")
        }
        return file
    }

    // MARK: 安装

    /// 安装前留一个标记：pkg 的 postinstall 看到它，会把设置窗口重新打开。
    /// preinstall 会先杀掉 MyType，所以标记不能放在进程里，只能落在磁盘上。
    static var relaunchMarker: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MyType/relaunch")
    }

    static func markRelaunchAfterUpdate() {
        let url = relaunchMarker
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? "1\n".write(to: url, atomically: true, encoding: .utf8)
    }

    static func clearRelaunchMarker() {
        try? FileManager.default.removeItem(at: relaunchMarker)
    }

    /// 交给系统的 installer（只装给当前用户）。pkg 的 preinstall 会停掉 MyType，所以这个进程很快就会退出。
    /// 如果装在系统目录，回退到拉起系统图形安装器向导让用户授权升级。
    /// 返回 true 表示走了静默安装，false 表示拉起了图形安装器向导。
    @discardableResult
    func install(package: URL, onFailure: ((String) -> Void)? = nil) throws -> Bool {
        let prefix = NSHomeDirectory() + "/Library/Input Methods/"
        guard Bundle.main.bundleURL.path.hasPrefix(prefix) else {
            if NSWorkspace.shared.open(package) {
                return false
            }
            Updater.clearRelaunchMarker()
            throw UpdateError("MyType 装在系统目录且无法打开安装器，请手动运行 \(package.lastPathComponent)。")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/installer")
        process.arguments = ["-pkg", package.path, "-target", "CurrentUserHomeDirectory"]
        // pkg 的脚本输出写进临时日志；安装器把 MyType 停掉后这边就没有界面了
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("mytype-install.log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        if let handle = try? FileHandle(forWritingTo: log) {
            process.standardOutput = handle
            process.standardError = handle
        }
        process.terminationHandler = { proc in
            guard proc.terminationStatus != 0 else { return }
            Updater.clearRelaunchMarker()
            let detail = (try? String(contentsOf: log, encoding: .utf8))?
                .split(separator: "\n")
                .suffix(3)
                .joined(separator: " ") ?? "退出码 \(proc.terminationStatus)"
            DispatchQueue.main.async {
                onFailure?("安装器失败：\(detail)")
            }
        }
        try process.run()
        return true
    }
}

/// 跟着 /releases/latest 的 302：等到地址里有 /releases/tag/<tag> 就停，不下载发布页。
private final class RedirectProbe: NSObject, URLSessionTaskDelegate {
    private let done = DispatchSemaphore(value: 0)
    private var finished = false
    var location: URL?
    var failure: Error?

    func wait() { done.wait() }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        if let url = request.url, Update.tag(fromURL: url.absoluteString) != nil {
            location = url
            completionHandler(nil)
        } else {
            completionHandler(request)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if location == nil, let url = task.currentRequest?.url,
           Update.tag(fromURL: url.absoluteString) != nil {
            location = url
        }
        if location == nil, let error {
            failure = error
        }
        if !finished {
            finished = true
            done.signal()
        }
    }
}
