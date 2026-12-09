import UIKit
import WebKit

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var webView: WKWebView!
    private var refreshControl: UIRefreshControl?
    private var config: [String: Any] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        loadConfig()
        applyAppearance()
        setupWebView()
        loadInitialUrl()
    }

    private func loadConfig() {
        guard let url = Bundle.main.url(forResource: "appConfig", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        config = json
    }

    private func applyAppearance() {
        let general = config["general"] as? [String: Any] ?? [:]
        let styling = config["styling"] as? [String: Any] ?? [:]
        let nav = config["navigation"] as? [String: Any] ?? [:]

        let darkMode = (styling["iosDarkMode"] as? String ?? "auto").lowercased()
        if darkMode == "light" {
            overrideUserInterfaceStyle = .light
        } else if darkMode == "dark" {
            overrideUserInterfaceStyle = .dark
        } else {
            overrideUserInterfaceStyle = .unspecified
        }

        let showBar = styling["showNavigationBar"] as? Bool ?? false
        navigationController?.setNavigationBarHidden(!showBar, animated: false)

        var titleText = general["appName"] as? String ?? "App"
        if let navTitles = nav["navigationTitles"] as? [String: Any],
           let titles = navTitles["titles"] as? [[String: Any]],
           let first = titles.first,
           let t = first["title"] as? String, !t.isEmpty {
            titleText = t
        }
        self.title = titleText

        if let barHex = styling["iosNavigationBarTintColor"] as? String,
           let barColor = UIColor(hex: barHex) {
            navigationController?.navigationBar.barTintColor = barColor
            navigationController?.navigationBar.backgroundColor = barColor
        }
        if let tintHex = styling["iosTintColor"] as? String,
           let tintColor = UIColor(hex: tintHex) {
            navigationController?.navigationBar.tintColor = tintColor
            view.tintColor = tintColor
        }
        if let bgHex = styling["androidBackgroundColor"] as? String,
           let bgColor = UIColor(hex: bgHex) {
            view.backgroundColor = bgColor
        } else {
            view.backgroundColor = .systemBackground
        }
    }

    private func setupWebView() {
        let userContent = WKUserContentController()

        if let cssUrl = Bundle.main.url(forResource: "customCSS", withExtension: "css"),
           let css = try? String(contentsOf: cssUrl, encoding: .utf8),
           !css.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let escaped = css
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "`", with: "\\`")
            let js = "(function(){var s=document.createElement('style');s.innerHTML=`\(escaped)`;document.head.appendChild(s);})();"
            userContent.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }

        if let jsUrl = Bundle.main.url(forResource: "customJS", withExtension: "js"),
           let js = try? String(contentsOf: jsUrl, encoding: .utf8),
           !js.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            userContent.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }

        let wkConfig = WKWebViewConfiguration()
        wkConfig.userContentController = userContent
        wkConfig.allowsInlineMediaPlayback = true

        webView = WKWebView(frame: .zero, configuration: wkConfig)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        view.addSubview(webView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        let nav = config["navigation"] as? [String: Any] ?? [:]
        if nav["iosPullToRefresh"] as? Bool ?? true {
            let rc = UIRefreshControl()
            rc.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
            webView.scrollView.addSubview(rc)
            refreshControl = rc
        }
    }

    @objc private func handleRefresh() {
        webView.reload()
    }

    private func loadInitialUrl() {
        let general = config["general"] as? [String: Any] ?? [:]
        let urlStr = general["initialUrl"] as? String ?? "https://edukit.vn"
        if let url = URL(string: urlStr) {
            webView.load(URLRequest(url: url))
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshControl?.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        refreshControl?.endRefreshing()
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }
}

private extension UIColor {
    convenience init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let rgb = UInt64(cleaned, radix: 16) else { return nil }
        self.init(
            red: CGFloat((rgb & 0xFF0000) >> 16) / 255.0,
            green: CGFloat((rgb & 0x00FF00) >> 8) / 255.0,
            blue: CGFloat(rgb & 0x0000FF) / 255.0,
            alpha: 1.0
        )
    }
}
