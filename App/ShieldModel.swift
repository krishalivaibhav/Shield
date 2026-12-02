import Foundation
import SafariServices
import ShieldCore

@MainActor
final class ShieldModel: ObservableObject {
    struct BlockerStatus: Identifiable {
        let definition: BlockerDefinition
        var enabled: Bool?
        var ruleCount: Int?
        var id: String { definition.id }
    }

    @Published var blockers: [BlockerStatus]
    @Published var webExtensionEnabled: Bool?
    @Published var lastUpdated: Date?
    @Published var allowlist: [String] = SharedStore.loadAllowlist()
    @Published var isUpdating = false
    @Published var statusMessage: String?

    /// e.g. com.krishalivaibhav.Shield (from Info.plist ShieldBundlePrefix).
    let bundlePrefix = Bundle.main.object(forInfoDictionaryKey: "ShieldBundlePrefix") as? String
        ?? (Bundle.main.bundleIdentifier ?? "com.krishalivaibhav.Shield")

    var webExtensionID: String { "\(bundlePrefix).ShieldTube" }
    func extensionID(_ blockerID: String) -> String { "\(bundlePrefix).\(blockerID)" }

    init() {
        blockers = FilterCatalog.blockers.map { BlockerStatus(definition: $0) }
        loadCounts()
    }

    /// Counts/date from the last runtime update, else from the bundled fallback lists.
    private func loadCounts() {
        if let url = SharedStore.metadataURL, let data = try? Data(contentsOf: url),
           let meta = try? JSONDecoder.iso.decode(SharedStore.Metadata.self, from: data) {
            lastUpdated = meta.lastUpdated
            for i in blockers.indices { blockers[i].ruleCount = meta.counts[blockers[i].id] }
        }
        if blockers.contains(where: { $0.ruleCount == nil }),
           let url = Bundle.main.url(forResource: "BundledFilters", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let counts = obj["counts"] as? [String: Int] ?? [:]
            for i in blockers.indices where blockers[i].ruleCount == nil {
                blockers[i].ruleCount = counts[blockers[i].id]
            }
            if lastUpdated == nil, let s = obj["generated"] as? String {
                lastUpdated = ISO8601DateFormatter().date(from: s)
            }
        }
    }

    // MARK: State

    func refreshStates() async {
        for i in blockers.indices {
            let id = extensionID(blockers[i].id)
            blockers[i].enabled = await withCheckedContinuation { cont in
                SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: id) { state, _ in
                    cont.resume(returning: state?.isEnabled)
                }
            }
        }
        let webID = webExtensionID
        webExtensionEnabled = await withCheckedContinuation { cont in
            SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: webID) { state, _ in
                cont.resume(returning: state?.isEnabled)
            }
        }
    }

    func openSafariSettings() {
        SFSafariApplication.showPreferencesForExtension(withIdentifier: webExtensionID) { _ in }
    }

    // MARK: Updating

    func updateFilters() async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }
        guard SharedStore.container != nil else {
            statusMessage = "App Group container unavailable. Check signing / DEVELOPMENT_TEAM."
            return
        }
        var meta = SharedStore.Metadata(lastUpdated: Date())
        var failures: [String] = []
        for blocker in FilterCatalog.blockers {
            statusMessage = "Updating \(blocker.title)…"
            do {
                // Download + convert off the main actor; conversion of ~80k rules takes a few seconds.
                let result = try await Task.detached(priority: .userInitiated) {
                    try await FilterBuilder.build(blocker)
                }.value
                guard let url = SharedStore.filterURL(blocker.id) else { continue }
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(result.json.utf8).write(to: url, options: .atomic)
                meta.counts[blocker.id] = result.safariRules
                if let i = blockers.firstIndex(where: { $0.id == blocker.id }) {
                    blockers[i].ruleCount = result.safariRules
                }
                try await reload(blocker.id)
            } catch {
                failures.append("\(blocker.title): \(error.localizedDescription)")
            }
        }
        if let url = SharedStore.metadataURL, let data = try? JSONEncoder.iso.encode(meta) {
            try? data.write(to: url, options: .atomic)
        }
        lastUpdated = meta.lastUpdated
        if !reloadTimeouts.isEmpty && failures.isEmpty {
            statusMessage = "Filters updated. Restart Safari (⌘Q) to apply them."
        } else {
            statusMessage = failures.isEmpty ? "Filters updated." : failures.joined(separator: "\n")
        }
        reloadTimeouts.removeAll()
        await refreshStates()
    }

    /// Asks Safari to reload one blocker. Safari sometimes never answers (seen on macOS 27.3 beta),
    /// so give up after 30 s; the new list is already on disk and Safari loads it on its next start.
    private func reload(_ blockerID: String) async throws {
        let id = extensionID(blockerID)
        // Safari reports a rejected rule list (bad JSON, unsupported regex, too many rules)
        // only through this error, so keep it instead of dropping it.
        let box = ErrorBox()
        let finished = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            let once = ResumeOnce(cont)
            SFContentBlockerManager.reloadContentBlocker(withIdentifier: id) { error in
                box.error = error
                once.resume(true)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 30) { once.resume(false) }
        }
        if !finished { reloadTimeouts.append(blockerID) }
        if let error = box.error { throw error }
    }
    private var reloadTimeouts: [String] = []

    private func reloadAll() async {
        var errors: [String] = []
        for blocker in blockers {
            do { try await reload(blocker.id) } catch { errors.append("\(blocker.definition.title): \(error.localizedDescription)") }
        }
        statusMessage = errors.isEmpty ? "Allowlist applied." : "Reload failed – " + errors.joined(separator: "; ")
    }

    // MARK: Allowlist

    func addAllowlisted(_ input: String) async {
        guard let domain = SharedStore.normalizeDomain(input) else {
            statusMessage = "\"\(input)\" is not a valid domain."
            return
        }
        guard !allowlist.contains(domain) else { return }
        allowlist.append(domain)
        allowlist.sort()
        await saveAllowlist()
    }

    func removeAllowlisted(_ domains: Set<String>) async {
        allowlist.removeAll { domains.contains($0) }
        await saveAllowlist()
    }

    private func saveAllowlist() async {
        do {
            try SharedStore.saveAllowlist(allowlist)
            await reloadAll()
        } catch {
            statusMessage = "Could not save allowlist: \(error.localizedDescription)"
        }
    }
}

extension JSONDecoder {
    static let iso: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
}

extension JSONEncoder {
    static let iso: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
}

/// Resumes a continuation exactly once, whichever of Safari's answer or the timeout comes first.
private final class ErrorBox: @unchecked Sendable {
    var error: Error?
}

private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var cont: CheckedContinuation<Bool, Never>?
    init(_ cont: CheckedContinuation<Bool, Never>) { self.cont = cont }
    func resume(_ value: Bool) {
        lock.lock(); let c = cont; cont = nil; lock.unlock()
        c?.resume(returning: value)
    }
}
