import SwiftUI
import WebKit

@main
struct MyBudgetApp: App {
    var body: some Scene {
        WindowGroup {
            BudgetWebView()
                .ignoresSafeArea()
                .background(Color(red: 0.31, green: 0.275, blue: 0.898))
        }
    }
}

/// Where the budget data lives: Documents/budget.json on the phone.
/// It is included in iPhone/iCloud backups and visible in the Files app under "My Budget".
enum BudgetStorage {
    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("budget.json")
    }

    static func load() -> String {
        (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
    }

    static func save(_ json: String) {
        try? json.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}

struct BudgetWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let contentController = WKUserContentController()

        // Hand the saved data to the page before its script runs.
        let saved = BudgetStorage.load()
        let literal = (try? JSONSerialization.data(withJSONObject: [saved]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        let boot = "window.__NATIVE_DATA = \(literal)[0];"
        contentController.addUserScript(
            WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        contentController.add(context.coordinator, name: "native")

        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.957, green: 0.961, blue: 0.984, alpha: 1)
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = false
        context.coordinator.webView = webView

        if let page = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler {
        weak var webView: WKWebView?

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let action = body["action"] as? String else { return }
            switch action {
            case "save":
                if let data = body["data"] as? String { BudgetStorage.save(data) }
            case "share":
                let name = (body["name"] as? String) ?? "my-budget.txt"
                let text = (body["text"] as? String) ?? ""
                share(fileName: name, text: text)
            default:
                break
            }
        }

        /// Opens the iPhone Share menu with the file (Save to Files, WhatsApp, Mail, AirDrop…).
        private func share(fileName: String, text: String) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                return
            }
            guard let webView = webView,
                  var top = webView.window?.rootViewController else { return }
            while let presented = top.presentedViewController { top = presented }

            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = webView
            sheet.popoverPresentationController?.sourceRect =
                CGRect(x: webView.bounds.midX, y: webView.bounds.midY, width: 1, height: 1)
            top.present(sheet, animated: true)
        }
    }
}
