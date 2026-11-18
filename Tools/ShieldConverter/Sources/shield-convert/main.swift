// shield-convert: downloads the filter lists and writes the bundled fallback rules.
//
// Usage: swift run --package-path Tools/ShieldConverter shield-convert [repo-root]
// Writes  Extensions/<ID>/blockerList.json  for each content blocker and
//         App/Resources/BundledFilters.json (rule counts + date shown by the app).
import Foundation
import ShieldCore

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
var counts: [String: Int] = [:]
var failed = false

for blocker in FilterCatalog.blockers {
    do {
        let result = try await FilterBuilder.build(blocker)
        // Validate: must parse as a non-empty JSON array.
        let parsed = try JSONSerialization.jsonObject(with: Data(result.json.utf8)) as? [Any]
        guard let parsed, !parsed.isEmpty else { throw NSError(domain: "shield", code: 1) }
        let out = root.appendingPathComponent("Extensions/\(blocker.id)/blockerList.json")
        try Data(result.json.utf8).write(to: out, options: .atomic)
        counts[blocker.id] = result.safariRules
        print("\(blocker.id): source=\(result.sourceRules) safari=\(result.safariRules) json=\(parsed.count) discarded=\(result.discardedRules) errors=\(result.errors)")
        if result.safariRules + FilterBuilder.reservedRules > 150_000 {
            print("  WARNING: \(blocker.id) is at the 150k limit; split its lists across more extensions.")
        }
    } catch {
        failed = true
        FileHandle.standardError.write(Data("\(blocker.id): FAILED \(error.localizedDescription)\n".utf8))
    }
}

let meta: [String: Any] = ["generated": ISO8601DateFormatter().string(from: Date()), "counts": counts]
let metaData = try JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted, .sortedKeys])
try metaData.write(to: root.appendingPathComponent("App/Resources/BundledFilters.json"))
exit(failed ? 1 : 0)
