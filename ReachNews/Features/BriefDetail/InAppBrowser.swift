import SwiftUI
import SafariServices

struct InAppBrowserDestination: Identifiable {
    let url: URL
    var id: String { url.absoluteString }

    init(url: URL) { self.url = url }

    init?(validating url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil, url.user == nil, url.password == nil else { return nil }
        self.url = url
    }
}

/// Safari's native in-app browser owns navigation and web credentials; API tokens are never injected.
struct InAppBrowser: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let configuration = SFSafariViewController.Configuration()
        configuration.entersReaderIfAvailable = false
        let controller = SFSafariViewController(url: url, configuration: configuration)
        controller.dismissButtonStyle = .done
        controller.view.accessibilityIdentifier = "native-in-app-browser"
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
