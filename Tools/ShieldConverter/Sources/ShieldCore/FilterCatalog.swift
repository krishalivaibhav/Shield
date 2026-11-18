import Foundation

/// One upstream filter list (Adblock Plus syntax).
public struct FilterSource: Sendable, Hashable {
    public let name: String
    public let url: URL
}

/// One Safari content blocker extension and the lists compiled into it.
/// Lists are split across extensions to stay under Safari's 150k rules-per-extension limit.
public struct BlockerDefinition: Sendable, Hashable, Identifiable {
    /// Short id; also the extension target name and the file name in the App Group container.
    public let id: String
    public let title: String
    public let sources: [FilterSource]
    /// Our own exception rules (Adblock Plus syntax), appended after the upstream lists.
    public var extraRules: [String] = []
}

public enum FilterCatalog {
    private static func src(_ name: String, _ url: String) -> FilterSource {
        FilterSource(name: name, url: URL(string: url)!)
    }

    public static let blockers: [BlockerDefinition] = [
        BlockerDefinition(id: "ShieldAds", title: "Ads", sources: [
            src("EasyList", "https://easylist.to/easylist/easylist.txt"),
        ]),
        BlockerDefinition(id: "ShieldPrivacy", title: "Privacy", sources: [
            src("EasyPrivacy", "https://easylist.to/easylist/easyprivacy.txt"),
            src("Peter Lowe's list",
                "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=0&mimetype=plaintext"),
        ], extraRules: [
            // YouTube stalls playback ("Experiencing interruptions?") when its own
            // playback-health/stats requests are blocked, so leave first-party
            // YouTube traffic alone on YouTube pages. Ads are handled by ShieldTube.
            "@@||youtube.com^$domain=youtube.com|youtube-nocookie.com",
            "@@||youtube-nocookie.com^$domain=youtube.com|youtube-nocookie.com",
            "@@||googlevideo.com^$domain=youtube.com|youtube-nocookie.com",
            "@@||ytimg.com^$domain=youtube.com|youtube-nocookie.com",
        ]),
        BlockerDefinition(id: "ShieldAnnoyances", title: "Annoyances", sources: [
            src("Fanboy's Social", "https://easylist.to/easylist/fanboy-social.txt"),
            src("EasyList Cookie", "https://secure.fanboy.co.nz/fanboy-cookiemonster.txt"),
        ]),
    ]
}
