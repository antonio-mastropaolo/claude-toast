import AppKit

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private weak var delegate: AppDelegate?
    private var muteItem: NSMenuItem?

    init(delegate: AppDelegate) {
        self.delegate = delegate
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configure()
    }

    private func configure() {
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "bell.badge", accessibilityDescription: "Claude Toast")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Claude Toast"
        }

        let menu = NSMenu()
        menu.delegate = self

        let testItem = NSMenuItem(title: "Test toast", action: #selector(testToast), keyEquivalent: "t")
        testItem.target = self
        menu.addItem(testItem)

        let mute = NSMenuItem(title: "Mute", action: #selector(toggleMute), keyEquivalent: "m")
        mute.target = self
        mute.state = .off
        muteItem = mute
        menu.addItem(mute)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Claude Toast", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    @objc private func testToast() {
        guard let delegate = delegate else { return }
        let payload = ToastPayload(
            title: "Test Toast",
            body: "If you can see this, the window manager is working.",
            level: .success,
            icon: nil,
            progress: nil,
            duration: 5.0
        )
        delegate.windowManager.show(payload: payload)
    }

    @objc private func toggleMute() {
        guard let delegate = delegate else { return }
        delegate.isMuted.toggle()
        muteItem?.state = delegate.isMuted ? .on : .off
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
