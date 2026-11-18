import ContentBlockerConverter
import Foundation

public struct BlockerBuildResult: Sendable {
    public let blockerID: String
    /// Safari content blocker JSON (array of rules), without the allowlist rule.
    public let json: String
    public let sourceRules: Int
    public let safariRules: Int
    /// Rules dropped because the 150k per-extension limit was hit.
    public let discardedRules: Int
    public let errors: Int
}

public enum FilterBuilderError: Error, LocalizedError {
    case badResponse(String, Int)
    public var errorDescription: String? {
        switch self {
        case let .badResponse(name, code): return "Download of \(name) failed (HTTP \(code))"
        }
    }
}

/// Downloads lists and converts them with AdGuard's SafariConverterLib.
public enum FilterBuilder {
    /// Rules reserved at the end of each extension for the allowlist rule(s).
    public static let reservedRules = 1

    public static func download(_ source: FilterSource) async throws -> [String] {
        var request = URLRequest(url: source.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("Shield/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FilterBuilderError.badResponse(source.name, http.statusCode)
        }
        let text = String(decoding: data, as: UTF8.self)
        return text.components(separatedBy: .newlines)
    }

    /// Converts already-downloaded Adblock Plus lines to Safari JSON.
    public static func convert(id: String, lines: [String]) -> BlockerBuildResult {
        // Safari 16.4+ syntax (macOS 14 ships Safari 17+), which allows 150k rules per extension.
        let result = ContentBlockerConverter().convertArray(
            rules: lines,
            safariVersion: .safari16_4,
            advancedBlocking: false
        )
        return BlockerBuildResult(
            blockerID: id,
            json: result.safariRulesJSON,
            sourceRules: result.sourceRulesCount,
            safariRules: result.safariRulesCount,
            discardedRules: result.discardedSafariRules,
            errors: result.errorsCount
        )
    }

    /// Downloads every list of a blocker (in parallel) and converts the union.
    public static func build(_ blocker: BlockerDefinition) async throws -> BlockerBuildResult {
        let lists = try await withThrowingTaskGroup(of: (Int, [String]).self) { group in
            for (index, source) in blocker.sources.enumerated() {
                group.addTask { (index, try await download(source)) }
            }
            var out = [[String]](repeating: [], count: blocker.sources.count)
            for try await (index, lines) in group { out[index] = lines }
            return out
        }
        // De-duplicate identical lines across lists (e.g. EasyPrivacy and Peter Lowe overlap).
        var seen = Set<String>()
        let merged = lists.joined().filter { seen.insert($0).inserted } + blocker.extraRules
        return convert(id: blocker.id, lines: merged)
    }
}
