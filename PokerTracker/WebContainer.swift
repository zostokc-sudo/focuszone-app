import SwiftUI
import WebKit
import UIKit

/// Affiche l'application web embarquée (index.html) et fait le pont avec iOS.
struct WebContainer: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let content = WKUserContentController()
        content.add(context.coordinator, name: "native")
        // copie de secours de l'historique, relue par la page si le stockage web a été vidé
        let saved = Storage.load() ?? "null"
        content.addUserScript(WKUserScript(source: "window.__NATIVE_STATE__ = \(saved);",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        content.addUserScript(WKUserScript(source: "window.__ON_MAC__ = \(ProcessInfo.processInfo.isiOSAppOnMac);",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let config = WKWebViewConfiguration()
        config.userContentController = content
        config.websiteDataStore = .default()

        let bg = UIColor(red: 0.024, green: 0.016, blue: 0.020, alpha: 1)
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = bg
        web.scrollView.backgroundColor = bg
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.uiDelegate = context.coordinator
        context.coordinator.web = web

        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler, WKUIDelegate {
        weak var web: WKWebView?

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "save":
                if let json = body["json"] as? String { Storage.save(json) }
            case "permission":
                Notifier.requestPermission()
            case "notifs":
                let items = body["items"] as? [[String: Any]] ?? []
                Notifier.schedule(items: items, sound: (body["sound"] as? Bool) ?? true)
            case "export":
                if let json = body["json"] as? String { share(json) }
            case "shareImage":
                if let b64 = body["png"] as? String, let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                    DispatchQueue.main.async { self.present(UIActivityViewController(activityItems: [img], applicationActivities: nil), orElse: {}) }
                }
            case "live":
                LiveBanner.handle(body)
            case "pending":
                let arr = UserDefaults.standard.array(forKey: "pendingRatings") as? [[String: Double]] ?? []
                if !arr.isEmpty, let data = try? JSONSerialization.data(withJSONObject: arr), let json = String(data: data, encoding: .utf8) {
                    UserDefaults.standard.removeObject(forKey: "pendingRatings")
                    DispatchQueue.main.async { self.web?.evaluateJavaScript("window.onNativeRatings && window.onNativeRatings(\(json))", completionHandler: nil) }
                }
            case "blockStatus":
                pushBlockStatus()
            case "blockPick":
                Task { @MainActor in
                    if FocusBlocker.shared.locked { self.pushBlockStatus(error: "locked"); return }
                    do { try await FocusBlocker.shared.requestAuthorization() }
                    catch { self.pushBlockStatus(error: "denied", why: FocusBlocker.reason(error)); return }
                    let view = BlockPickerView(selection: FocusBlocker.shared.selection) { sel in
                        FocusBlocker.shared.selection = sel
                        FocusBlocker.shared.apply()
                        self.pushBlockStatus()
                    }
                    self.present(UIHostingController(rootView: view), orElse: { self.pushBlockStatus(error: "picker") })
                }
            case "blockStart":
                let minutes = body["minutes"] as? Int ?? 0
                Task { @MainActor in
                    do { try await FocusBlocker.shared.requestAuthorization() }
                    catch { self.pushBlockStatus(error: "denied", why: FocusBlocker.reason(error)); return }
                    if !FocusBlocker.shared.hasSelection { self.pushBlockStatus(error: "none"); return }
                    self.pushBlockStatus(error: FocusBlocker.shared.start(minutes: minutes))
                }
            case "blockConfirm":
                let minutes = body["minutes"] as? Int ?? 30
                let language = body["lang"] as? String ?? "en"
                Task { @MainActor in
                    do { try await FocusBlocker.shared.requestAuthorization() }
                    catch { self.pushBlockStatus(error: "denied", why: FocusBlocker.reason(error)); return }
                    let view = ConfirmBlockView(minutes: minutes, language: language, selection: FocusBlocker.shared.selection) { sel in
                        FocusBlocker.shared.selection = sel
                        FocusBlocker.shared.apply()
                        self.pushBlockStatus(error: FocusBlocker.shared.start(minutes: minutes))
                    }
                    self.present(UIHostingController(rootView: view), orElse: { self.pushBlockStatus(error: "picker") })
                }
            case "repair":
                Task { @MainActor in
                    let result = await FocusBlocker.shared.repair()
                    self.pushBlockStatus(error: "repair", why: result)
                }
            case "support":
                let language = body["lang"] as? String ?? "en"
                self.openSupport(language: language)
            case "night":
                let on = body["on"] as? Bool ?? false
                let start = body["start"] as? Int ?? 22 * 60
                let end = body["end"] as? Int ?? 7 * 60
                Task { @MainActor in
                    if on {
                        do { try await FocusBlocker.shared.requestAuthorization() }
                        catch { self.pushBlockStatus(error: "denied", why: FocusBlocker.reason(error)); return }
                    }
                    self.pushBlockStatus(error: FocusBlocker.shared.setNight(on: on, start: start, end: end))
                }
            case "usage":
                let language = body["lang"] as? String ?? "en"
                Task { @MainActor in
                    do { try await FocusBlocker.shared.requestAuthorization() }
                    catch { self.pushBlockStatus(error: "denied", why: FocusBlocker.reason(error)); return }
                    let view = UsageSheet(language: language, selection: FocusBlocker.shared.selection)
                    self.present(UIHostingController(rootView: view), orElse: {})
                }
            case "proStatus":
                pushPro()
            case "proBuy":
                if let id = body["id"] as? String { Task { @MainActor in await ProStore.shared.buy(id); self.pushPro() } }
            case "proRestore":
                Task { @MainActor in await ProStore.shared.restore(); self.pushPro() }
            case "openURL":
                if let text = body["url"] as? String, let url = URL(string: text), url.scheme == "https" {
                    DispatchQueue.main.async { UIApplication.shared.open(url) }
                }
            case "blockStop":
                FocusBlocker.shared.stop()
                pushBlockStatus()
            default:
                break
            }
        }

        // confirm() / alert() de la page (sinon WKWebView les ignore)
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Annuler", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            present(alert, orElse: { completionHandler(false) })
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            present(alert, orElse: { completionHandler() })
        }

        /// Envoie l'état de l'abonnement à la page (window.onNativePro).
        private func pushPro() {
            Task { @MainActor in
                let status = await ProStore.shared.status()
                guard let data = try? JSONSerialization.data(withJSONObject: status),
                      let json = String(data: data, encoding: .utf8) else { return }
                _ = try? await self.web?.evaluateJavaScript("window.onNativePro && window.onNativePro(\(json)); true")
            }
        }

        /// Envoie l'état du blocage à la page (window.onNativeBlock).
        private func pushBlockStatus(error: String? = nil, why: String? = nil) {
            let status = FocusBlocker.shared.status(error: error, why: why)
            guard let data = try? JSONSerialization.data(withJSONObject: status),
                  let json = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                self.web?.evaluateJavaScript("window.onNativeBlock && window.onNativeBlock(\(json))", completionHandler: nil)
            }
        }

        /// Ouvre un e-mail au support avec les informations techniques (que la personne relit avant d'envoyer).
        private func openSupport(language: String) {
            let diag = FocusBlocker.shared.diagnostic()
            let intro = language == "fr" ? "Décris ton problème ici :\n\n\n— Infos techniques (tu peux les relire) —\n" : "Describe your issue here:\n\n\n— Technical info (you can review it) —\n"
            var parts = URLComponents(string: "mailto:focuszonesupport@gmail.com")!
            parts.queryItems = [URLQueryItem(name: "subject", value: "Focus Zone – support"), URLQueryItem(name: "body", value: intro + diag)]
            guard let url = parts.url else { return }
            DispatchQueue.main.async {
                UIApplication.shared.open(url) { ok in
                    if !ok {
                        UIPasteboard.general.string = diag
                        self.pushBlockStatus(error: "mail")
                    }
                }
            }
        }

        private func share(_ json: String) {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("focus.json")
            do { try json.write(to: file, atomically: true, encoding: .utf8) } catch { return }
            present(UIActivityViewController(activityItems: [file], applicationActivities: nil), orElse: {})
        }

        private func present(_ controller: UIViewController, orElse fallback: () -> Void) {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
            guard var top = window?.rootViewController else { fallback(); return }
            while let next = top.presentedViewController { top = next }
            top.present(controller, animated: true)
        }
    }
}
