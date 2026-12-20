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
        #if DEBUG
        // Xcode's SwiftPM test runner may be outside the build products, so
        // Bundle.main can be the toolchain's own executable. The test wrapper
        // supplies SwiftPM's actual product directory. Never use this for an app.
        if Bundle.main.bundleURL.pathExtension != "app",
           let path = ProcessInfo.processInfo.environment["IPTVMAC_TEST_RESOURCE_BUNDLE"],
           !path.isEmpty,
           let bundle = Bundle(url: URL(fileURLWithPath: path, isDirectory: true)),
           bundle.bundleURL.lastPathComponent == bundleName {
            return bundle
        }
        #endif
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
