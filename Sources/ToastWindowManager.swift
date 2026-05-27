import AppKit
import SwiftUI

/// Manages a stack of borderless floating toast windows in the top-right of the primary screen.
@MainActor
final class ToastWindowManager {
    /// Vertical gap between stacked toasts in points.
    /// Per DESIGN.md §"Stacking gap between toasts" = 10pt.
    static let stackGap: CGFloat = 10

    /// Distance from the top edge of the screen's visible frame to the first toast.
    /// Per DESIGN.md §14: 20pt from top.
    static let topInset: CGFloat = 20

    /// Distance from the right edge of the screen's visible frame.
    /// Per DESIGN.md §14: 20pt from trailing.
    static let rightInset: CGFloat = 20

    /// Toast content width (designer's ToastView pins itself to 360pt).
    static let toastContentWidth: CGFloat = 360

    /// Padding around the toast inside its host window so the contained
    /// drop shadow renders without clipping. DESIGN.md §14 (v3): the
    /// shadow is now a single 6pt-radius / y4 layer at 22% — total
    /// bleed only needs 24pt (12pt per side).
    static let shadowBleed: CGFloat = 12

    private var windows: [ToastWindow] = []

    func show(payload: ToastPayload) {
        let duration = payload.duration ?? 5.0
        let windowWidth = Self.toastContentWidth + Self.shadowBleed * 2
        let window = ToastWindow(payload: payload, width: windowWidth) { [weak self] dismissed in
            self?.remove(dismissed)
        }
        windows.append(window)
        layout()
        window.present()

        if duration > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak window] in
                guard let self = self, let window = window else { return }
                if self.windows.contains(where: { $0 === window }) {
                    window.dismiss()
                }
            }
        }
    }

    private func remove(_ window: ToastWindow) {
        windows.removeAll { $0 === window }
        layout()
    }

    private func layout() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        var y = visible.maxY - Self.topInset

        for window in windows {
            let frame = window.frame
            let originY = y - frame.height
            let originX = visible.maxX - frame.width - Self.rightInset
            window.setFrameOrigin(NSPoint(x: originX, y: originY))
            y = originY - Self.stackGap
        }
    }
}

/// Borderless floating window that hosts a SwiftUI ToastView.
final class ToastWindow: NSPanel {
    private let payload: ToastPayload
    private let onDismiss: (ToastWindow) -> Void
    private var hostingView: NSHostingView<AnyView>?

    init(payload: ToastPayload, width: CGFloat, onDismiss: @escaping (ToastWindow) -> Void) {
        self.payload = payload
        self.onDismiss = onDismiss

        // Initial frame — height is set by the SwiftUI view's intrinsic size, with a safe default.
        let initialFrame = NSRect(x: 0, y: 0, width: width, height: 96)
        super.init(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.isReleasedWhenClosed = false
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = false // ToastView draws its own shadow
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.ignoresMouseEvents = false
        self.hidesOnDeactivate = false
        self.becomesKeyOnlyIfNeeded = true

        // Captured weakly so the SwiftUI gesture-based dismiss tears down the window.
        weak var weakSelf: ToastWindow?
        let view = ToastView(
            title: payload.title,
            body: payload.body.isEmpty ? nil : payload.body,
            level: payload.level,
            iconSystemName: payload.icon,
            progress: payload.progress,
            meta: nil,
            onDismiss: { weakSelf?.dismiss() }
        )
        .padding(ToastWindowManager.shadowBleed) // room for contained drop shadow

        let host = NSHostingView(rootView: AnyView(view))
        host.translatesAutoresizingMaskIntoConstraints = false
        self.hostingView = host
        weakSelf = self

        // Wrap in a container that handles click-to-dismiss without swallowing taps the view itself wants.
        let container = ToastContainerView(frame: NSRect(origin: .zero, size: initialFrame.size))
        container.onClick = { [weak self] in self?.dismiss() }
        container.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            host.topAnchor.constraint(equalTo: container.topAnchor),
            host.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        self.contentView = container

        // Resize window to the hosted view's intrinsic content size.
        let fitting = host.fittingSize
        let height = max(fitting.height, 48)
        self.setContentSize(NSSize(width: width, height: height))
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func present() {
        self.alphaValue = 0
        self.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            self.animator().alphaValue = 1
        }
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self = self else { return }
            self.orderOut(nil)
            self.onDismiss(self)
        })
    }
}

/// NSView subclass that forwards a click anywhere on the toast to the dismiss closure.
final class ToastContainerView: NSView {
    var onClick: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override var isFlipped: Bool { false }

    // Make sure we get hit-tested even though we're transparent.
    override func hitTest(_ point: NSPoint) -> NSView? {
        return super.hitTest(point) ?? self
    }
}
