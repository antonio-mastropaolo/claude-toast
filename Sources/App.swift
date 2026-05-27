import AppKit
import SwiftUI

@main
struct ClaudeToastApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // Belt-and-suspenders with LSUIElement
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItemController: StatusItemController?
    private var listener: ToastHTTPListener?
    let windowManager = ToastWindowManager()
    var isMuted: Bool = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItemController = StatusItemController(delegate: self)

        let portString = ProcessInfo.processInfo.environment["CLAUDE_TOAST_PORT"] ?? "8765"
        let port = UInt16(portString) ?? 8765

        listener = ToastHTTPListener(port: port) { [weak self] payload in
            guard let self = self else { return }
            if self.isMuted { return }
            DispatchQueue.main.async {
                self.windowManager.show(payload: payload)
            }
        }
        do {
            try listener?.start()
            NSLog("ClaudeToast: listening on 127.0.0.1:\(port)")
        } catch {
            NSLog("ClaudeToast: failed to start listener: \(error)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        listener?.stop()
    }
}
