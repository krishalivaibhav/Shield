import Foundation
// Linking AppKit and SafariServices matters: without them PlugInKit reports "misconfigured plugin;
// external subsystem [NSSharingService_Subsystem] not present", the host handshake never
// completes, and Safari times out after two minutes with no rules loaded.
import AppKit
import SafariServices

/// Shared by ShieldAds, ShieldPrivacy and ShieldAnnoyances; each target sets
/// ShieldBlockerID in its Info.plist and bundles its own blockerList.json fallback.
///
/// The rules are handed to Safari as a file URL, not as in-memory data: a multi-megabyte
/// NSData attachment stalls the XPC reply and Safari gives up after two minutes
/// (SFErrorDomain 3 / WKErrorDomain 7), leaving the blocker with no rules at all.
final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    // Referenced so the linker keeps AppKit and SafariServices (imports alone are dropped when unused).
    private static let linkage: [AnyClass] = [NSWorkspace.self, SFContentBlockerManager.self]

    func beginRequest(with context: NSExtensionContext) {
        _ = Self.linkage
        let blockerID = Bundle.main.object(forInfoDictionaryKey: "ShieldBlockerID") as? String ?? ""
        let bundled = Bundle.main.url(forResource: "blockerList", withExtension: "json")
        let attachment: NSItemProvider
        if let url = SharedStore.blockerListFile(for: blockerID, bundled: bundled), let p = NSItemProvider(contentsOf: url) {
            attachment = p
        } else {
            let data = SharedStore.blockerListData(for: blockerID, bundled: bundled)
            attachment = NSItemProvider(item: data as NSData, typeIdentifier: "public.json")
        }
        let item = NSExtensionItem()
        item.attachments = [attachment]
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }
}
