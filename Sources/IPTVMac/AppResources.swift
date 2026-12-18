import Foundation
import AppKit

/// SwiftPM's generated Bundle.module accessor traps if it cannot find its
/// original build-directory bundle. The distributed .app stores resources
/// under Contents/Resources, and may be moved or renamed by Finder.
enum AppResources {
    private static let bundleName = "IPTVMac_IPTVMac.bundle"

    static let resourceBundle: Bundle? = {
        let roots = [Bundle.main.resourceURL,
                     Bundle.main.executableURL?.deletingLastPathComponent(),
                     Bundle.main.bundleURL].compactMap { $0 }
        for root in roots {
            if let bundle = Bundle(url: root.appendingPathComponent(bundleName, isDirectory: true)) {
                return bundle
            }
        }
        // Useful for development and App Store packaging variants; never
        // invoke the generated accessor because a missing bundle is recoverable.
        if let url = Bundle.main.url(forResource: "IPTVMac_IPTVMac", withExtension: "bundle"),
           let bundle = Bundle(url: url) { return bundle }
        return nil
    }()

    static func wonderImageURL(_ asset: String) -> URL? {
        let name = "wonder-" + asset
        if let url = resourceBundle?.url(forResource: name, withExtension: "jpg") { return url }
        return Bundle.main.url(forResource: name, withExtension: "jpg")
    }

    static func wonderImage(_ asset: String) -> NSImage? {
        guard let url = wonderImageURL(asset), let image = NSImage(contentsOf: url), image.isValid else { return nil }
        return image
    }
}
