import AppKit
import CuefinCore
import SwiftUI
import WebKit

/// The signed application contains these sources. No model response, JPEG or
/// user preference is interpolated into the program or its HTML.
enum IllustrationAssets {
    static func url(_ name: String, type: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: type, subdirectory: "Illustrations") {
            return url
        }
        #if DEBUG
        return Bundle.module.url(forResource: name, withExtension: type, subdirectory: "Illustrations")
        #else
        return nil
        #endif
    }

    static let script: String? = {
        var source = ""
        for name in ["ink", "mesh", "models", "sketch", "stage"] {
            guard let url = url(name, type: "js"),
                  let js = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            source += js + "\n"
        }
        return source + """
        window.stage = new CuefinInk.Stage(document.querySelector("canvas"), index => {
          window.webkit.messageHandlers.part.postMessage([window.renderID, index]);
        });
        """
    }()

    static let page = """
    <!doctype html><html lang="en"><head><meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
    <style>html,body {margin:0; overflow:hidden; background:#f3f7fd} canvas {display:block; width:100%; height:auto}</style>
    </head><body><canvas width="1000" height="500" aria-label="Illustration"></canvas></body></html>
    """
}

struct IllustrationView: NSViewRepresentable {
    struct Camera: Equatable {
        enum Action: String { case reset, left, right, closer, farther }
        let id = UUID()
        let action: Action
    }
    let id: UUID
    let visual: Visual
    let focus: Int?
    let paused: Bool
    let reduced: Bool
    var camera: Camera?
    let pick: (Int) -> Void
    var failed: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> WKWebView { context.coordinator.makeView() }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.update(self, view: view)
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.disconnect(view)
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        private var current: IllustrationView?
        private var ready = false
        private var shown: UUID?
        private var camera: Camera?
        private var paused: Bool?
        private var reduced: Bool?
        private var active = true
        var didRender: (() -> Void)?

        func makeView() -> WKWebView {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            config.preferences.javaScriptCanOpenWindowsAutomatically = false
            config.defaultWebpagePreferences.allowsContentJavaScript = false
            let bridge = config.userContentController
            bridge.add(self, contentWorld: .defaultClient, name: "part")
            if let source = IllustrationAssets.script {
                bridge.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd,
                                                  forMainFrameOnly: true, in: .defaultClient))
            }
            let view = WKWebView(frame: .zero, configuration: config)
            view.navigationDelegate = self
            view.allowsMagnification = false
            view.allowsBackForwardNavigationGestures = false
            view.loadHTMLString(IllustrationAssets.page, baseURL: nil)
            return view
        }

        func disconnect(_ view: WKWebView) {
            active = false
            current = nil
            didRender = nil
            view.navigationDelegate = nil
            view.configuration.userContentController.removeScriptMessageHandler(forName: "part", contentWorld: .defaultClient)
            view.stopLoading()
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(navigationAction.request.url?.absoluteString == "about:blank" &&
                            navigationAction.targetFrame?.isMainFrame == true ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            ready = true
            if let current { update(current, view: webView) }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { current?.failed() }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { current?.failed() }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) { current?.failed() }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "part", message.frameInfo.isMainFrame,
                  let value = message.body as? [Any], value.count == 2, let current,
                  value[0] as? String == current.id.uuidString, let index = value[1] as? Int,
                  current.visual.parts.indices.contains(index) else { return }
            current.pick(index)
        }

        func update(_ input: IllustrationView, view: WKWebView) {
            current = input
            guard ready, active else { return }
            if shown != input.id {
                guard input.visual.photo == nil,
                      let data = try? JSONEncoder().encode(input.visual),
                      let drawing = try? JSONSerialization.jsonObject(with: data) else { input.failed(); return }
                shown = input.id
                paused = input.paused
                reduced = input.reduced
                camera = input.camera
                let values: [String: Any] = [
                    "key": input.id.uuidString, "drawing": drawing, "names": input.visual.parts,
                    "activePart": input.focus ?? 0, "hold": input.paused, "reduce": input.reduced
                ]
                execute("""
                    window.renderID = key;
                    window.stage.show({visual:drawing, parts:names, focus:activePart, paused:hold, reduced:reduce});
                    """, args: values, in: view, rendered: true)
                return
            }
            if paused != input.paused || reduced != input.reduced {
                paused = input.paused
                reduced = input.reduced
                execute("window.stage.motion(hold, reduce);",
                        args: ["hold": input.paused, "reduce": input.reduced], in: view)
            }
            if let command = input.camera, command != camera {
                camera = command
                execute("""
                    switch (action) {
                      case "reset": window.stage.resetCamera(); break;
                      case "left": window.stage.turn(-0.32,0); break;
                      case "right": window.stage.turn(0.32,0); break;
                      case "closer": window.stage.turn(0,0,1.15); break;
                      case "farther": window.stage.turn(0,0,1/1.15); break;
                    }
                    """, args: ["action": command.action.rawValue], in: view)
            }
        }

        private func execute(_ code: String, args: [String: Any], in view: WKWebView, rendered: Bool = false) {
            let expected = shown
            view.callAsyncJavaScript(code, arguments: args, in: nil, in: .defaultClient) { [weak self] result in
                guard let self, self.active, self.shown == expected else { return }
                switch result {
                case .success: if rendered { self.didRender?() }
                case .failure: self.current?.failed()
                }
            }
        }
    }
}
