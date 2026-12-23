import Foundation

enum SunTzuResources {
    static let bundle: Bundle? = {
        let main = Bundle.main
        if main.bundleURL.pathExtension == "appex" {
            // iOS embeds the Widget in the containing app's PlugIns directory.
            let appURL = main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            return Bundle(url: appURL)
        }
        return main
    }()
}
