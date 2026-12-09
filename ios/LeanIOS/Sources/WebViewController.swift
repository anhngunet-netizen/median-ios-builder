import UIKit
import WebKit
import SafariServices

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var webView: WKWebView!
    private var progressView: UIProgressView!
    private var refreshControl: UIRefreshControl?
    private var splashView: UIView?
    private var config: [String: Any] = [:]
    private var progressObserver: NSKeyValueObservation?
    private var lastLoadedURL: URL?

    override var prefersStatusBarHidden: Bool {
        let studio = config["studioOptions"] as? [String: Any] ?? [:]
        return studio["fullScreen"] as? Bool ?? false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        loadConfig()
        applyAppearance()
        setupProgressBar()
        setupWebView()
        setupSplashIfNeeded()
        loadInitialUrl()
    }

    deinit {
        progressObserver?.invalidate()
    }

    private func loadConfig() {
        guard let url = Bundle.main.url(forResource: "appConfig", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        config = json
    }

    private func studioOption<T>(_ key: String, default defaultValue: T) -> T {
        let studio = config["studioOptions"] as? [String: Any] ?? [:]
        return (studio[key] as? T) ?? defaultValue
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

        if showBar && studioOption("showHomeButton", default: false) {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "Trang chủ",
                style: .plain,
                target: self,
                action: #selector(handleHomeTap)
            )
        }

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

    private func setupProgressBar() {
        progressView = UIProgressView(progressViewStyle: .bar)
        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.isHidden = true
        if let tintHex = (config["styling"] as? [String: Any])?["iosTintColor"] as? String,
           let tintColor = UIColor(hex: tintHex) {
            progressView.progressTintColor = tintColor
        }
        view.addSubview(progressView)
        NSLayoutConstraint.activate([
            progressView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            progressView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressView.heightAnchor.constraint(equalToConstant: 2.5)
        ])
    }

    private func setupWebView() {
        let userContent = WKUserContentController()

        if !studioOption("textSelection", default: true) {
            let noSelect = "var s=document.createElement('style');s.innerHTML='*{-webkit-user-select:none!important;user-select:none!important;-webkit-touch-callout:none!important;}';document.head.appendChild(s);"
            userContent.addUserScript(WKUserScript(source: noSelect, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }

        if !studioOption("supportZoom", default: true) {
            let noZoom = "var m=document.querySelector('meta[name=viewport]');if(!m){m=document.createElement('meta');m.name='viewport';document.head.appendChild(m);}m.content='width=device-width,initial-scale=1.0,maximum-scale=1.0,user-scalable=no';"
            userContent.addUserScript(WKUserScript(source: noZoom, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }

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
        webView.scrollView.showsVerticalScrollIndicator = studioOption("scrollBars", default: false)
        webView.scrollView.showsHorizontalScrollIndicator = studioOption("scrollBars", default: false)

        if studioOption("desktopMode", default: false) {
            webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        }

        view.insertSubview(webView, belowSubview: progressView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        if studioOption("showProgressBar", default: true) {
            progressObserver = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                guard let self = self else { return }
                let p = Float(wv.estimatedProgress)
                self.progressView.isHidden = p >= 1.0 || p <= 0.0
                self.progressView.setProgress(p, animated: true)
            }
        }

        let nav = config["navigation"] as? [String: Any] ?? [:]
        if nav["iosPullToRefresh"] as? Bool ?? true {
            let rc = UIRefreshControl()
            rc.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
            webView.scrollView.addSubview(rc)
            refreshControl = rc
        }
    }

    private func setupSplashIfNeeded() {
        let splashMs: Int = studioOption("splashDurationMs", default: 0)
        guard splashMs > 0 else { return }

        let styling = config["styling"] as? [String: Any] ?? [:]
        let splash = styling["splashScreen"] as? [String: Any] ?? [:]
        let iosSplash = splash["ios"] as? [String: Any] ?? [:]
        let bgHex = iosSplash["backgroundColor"] as? String ?? "#FFFFFF"

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor(hex: bgHex) ?? .systemBackground

        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = (config["general"] as? [String: Any])?["appName"] as? String ?? ""
        label.font = .boldSystemFont(ofSize: 20)
        label.textAlignment = .center
        overlay.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: overlay.centerYAnchor)
        ])

        view.addSubview(overlay)
        self.splashView = overlay

        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(splashMs)) {
            UIView.animate(withDuration: 0.25, animations: {
                overlay.alpha = 0
            }, completion: { _ in
                overlay.removeFromSuperview()
            })
        }
    }

    @objc private func handleHomeTap() {
        loadInitialUrl()
    }

    @objc private func handleRefresh() {
        if webView.url == nil, let last = lastLoadedURL {
            loadRequest(for: last)
        } else {
            webView.reload()
        }
    }

    private func loadRequest(for url: URL) {
        let cacheMode = studioOption("cacheMode", default: "default").lowercased()
        let policy: URLRequest.CachePolicy
        if cacheMode == "no_cache" {
            policy = .reloadIgnoringLocalAndRemoteCacheData
        } else if cacheMode == "high" {
            policy = .returnCacheDataElseLoad
        } else {
            policy = .useProtocolCachePolicy
        }
        webView.load(URLRequest(url: url, cachePolicy: policy))
    }

    private func loadInitialUrl() {
        let sourceType = studioOption("sourceType", default: "url").lowercased()
        if sourceType == "local",
           let localIndex = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "local_site") {
            webView.loadFileURL(localIndex, allowingReadAccessTo: localIndex.deletingLastPathComponent())
            return
        }

        let general = config["general"] as? [String: Any] ?? [:]
        var urlStr = (general["initialUrl"] as? String ?? "https://edukit.vn").trimmingCharacters(in: .whitespacesAndNewlines)
        if !urlStr.isEmpty && !urlStr.hasPrefix("http://") && !urlStr.hasPrefix("https://") {
            urlStr = "https://" + urlStr
        }
        if let url = URL(string: urlStr) {
            lastLoadedURL = url
            loadRequest(for: url)
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "file" || scheme == "about" {
            decisionHandler(.allow)
            return
        }
        if scheme != "http" && scheme != "https" {
            if studioOption("allowExternalUrls", default: true) {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
            return
        }
        if studioOption("httpsOnly", default: false) && scheme == "http" {
            decisionHandler(.cancel)
            return
        }
        if !studioOption("openLinksInWebView", default: true),
           navigationAction.navigationType == .linkActivated,
           let baseHost = lastLoadedURL?.host,
           let targetHost = url.host,
           baseHost != targetHost {
            let safari = SFSafariViewController(url: url)
            present(safari, animated: true)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let u = webView.url, u.scheme == "http" || u.scheme == "https" {
            lastLoadedURL = u
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshControl?.endRefreshing()
        if studioOption("liveToolbarTitle", default: false), let pageTitle = webView.title, !pageTitle.isEmpty {
            self.title = pageTitle
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        refreshControl?.endRefreshing()
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        let alert = UIAlertController(
            title: "Không thể tải trang",
            message: error.localizedDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Thử lại", style: .default) { [weak self] _ in
            if let last = self?.lastLoadedURL {
                self?.loadRequest(for: last)
            } else {
                self?.loadInitialUrl()
            }
        })
        alert.addAction(UIAlertAction(title: "Đóng", style: .cancel))
        present(alert, animated: true)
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
