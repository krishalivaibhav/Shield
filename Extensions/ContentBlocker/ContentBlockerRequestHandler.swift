import Foundation

/// Shared by ShieldAds, ShieldPrivacy and ShieldAnnoyances; each target sets
/// ShieldBlockerID in its Info.plist and bundles its own blockerList.json fallback.
final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let blockerID = Bundle.main.object(forInfoDictionaryKey: "ShieldBlockerID") as? String ?? ""
        let bundled = Bundle.main.url(forResource: "blockerList", withExtension: "json")
        let data = SharedStore.blockerListData(for: blockerID, bundled: bundled)
        let attachment = NSItemProvider(item: data as NSData, typeIdentifier: "public.json")
        let item = NSExtensionItem()
        item.attachments = [attachment]
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }
}
