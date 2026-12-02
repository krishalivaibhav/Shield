import Foundation

/// Shared App Group storage used by the host app and all content blocker extensions.
///
/// Layout inside the group container:
///   Filters/<BlockerID>.json   rules downloaded + converted by "Update filters"
///   allowlist.json             ["example.com", ...] domains where blocking is off
///   metadata.json              last update date and rule counts
enum SharedStore {
    /// Group id comes from Info.plist key ShieldAppGroup = $(TeamIdentifierPrefix)<bundle prefix>,
    /// so it automatically tracks DEVELOPMENT_TEAM.
    static var groupID: String {
        Bundle.main.object(forInfoDictionaryKey: "ShieldAppGroup") as? String ?? "com.krishalivaibhav.Shield"
    }

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    static func filterURL(_ blockerID: String) -> URL? {
        container?.appendingPathComponent("Filters/\(blockerID).json")
    }

    static var allowlistURL: URL? { container?.appendingPathComponent("allowlist.json") }
    static var metadataURL: URL? { container?.appendingPathComponent("metadata.json") }

    struct Metadata: Codable {
        var lastUpdated: Date?
        var counts: [String: Int] = [:]
    }

    // MARK: Allowlist

    static func loadAllowlist() -> [String] {
        guard let url = allowlistURL, let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return list
    }

    static func saveAllowlist(_ domains: [String]) throws {
        guard let url = allowlistURL else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(domains).write(to: url, options: .atomic)
    }

    /// Normalises user input such as "https://www.Example.com/path" to "example.com".
    static func normalizeDomain(_ input: String) -> String? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let host = URL(string: s)?.host, s.contains("://") { s = host }
        s = s.split(separator: "/").first.map(String.init) ?? ""
        if s.hasPrefix("www.") { s.removeFirst(4) }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
        guard s.contains("."), s.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return s
    }

    /// A single rule appended LAST so it overrides every earlier rule on allowlisted sites.
    /// "*domain" makes if-domain also match subdomains.
    static func allowlistRule(_ domains: [String]) -> String? {
        guard !domains.isEmpty else { return nil }
        let rule: [String: Any] = [
            "trigger": ["url-filter": ".*", "if-domain": domains.map { "*" + $0 }],
            "action": ["type": "ignore-previous-rules"],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: rule) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: Rules for an extension

    /// A file with the final rules for Safari: the source file itself when there is no allowlist,
    /// otherwise a copy with the allowlist rule appended, written to a temporary file.
    static func blockerListFile(for blockerID: String, bundled: URL?) -> URL? {
        var source: URL? = nil
        if let url = filterURL(blockerID), FileManager.default.fileExists(atPath: url.path) { source = url }
        else if let url = bundled { source = url }
        guard let src = source else { return nil }
        if loadAllowlist().isEmpty { return src }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(blockerID + "-rules.json")
        do { try blockerListData(for: blockerID, bundled: bundled).write(to: out, options: .atomic); return out }
        catch { return nil }
    }

    /// Updated rules from the group container if present, otherwise the bundled copy,
    /// with the allowlist rule appended.
    static func blockerListData(for blockerID: String, bundled: URL?) -> Data {
        var json = ""
        if let url = filterURL(blockerID), let data = try? Data(contentsOf: url) {
            json = String(decoding: data, as: UTF8.self)
        } else if let url = bundled, let data = try? Data(contentsOf: url) {
            json = String(decoding: data, as: UTF8.self)
        }
        json = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard json.hasPrefix("["), json.hasSuffix("]") else {
            // Safari rejects an empty list, so return a harmless no-op rule.
            return Data(#"[{"trigger":{"url-filter":"^shield-noop:"},"action":{"type":"block"}}]"#.utf8)
        }
        if let rule = allowlistRule(loadAllowlist()) {
            json.removeLast() // drop "]" and append without re-parsing megabytes of JSON
            let body = json.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
            json += (body.isEmpty ? "" : ",") + rule + "]"
        }
        return Data(json.utf8)
    }
}
