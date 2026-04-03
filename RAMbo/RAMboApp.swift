import SwiftUI
import AppKit
import Combine

@main
struct RAMboApp: App {
    static let cpuIcon = makeCPUMenuBarIcon()
    static let ramIcon = makeRAMMenuBarIcon()

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ProcessStore()
    private var statusController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusController = StatusBarController(store: store)
    }
}

@MainActor
private final class StatusBarController: NSObject {
    private static let popoverWidth: CGFloat = 320
    private static let maxPopoverHeight: CGFloat = 480

    private let store: ProcessStore
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let menu = NSMenu()
    private let hostingController: NSHostingController<AnyView>
    private var cancellables: Set<AnyCancellable> = []

    init(store: ProcessStore) {
        self.store = store
        self.hostingController = NSHostingController(
            rootView: AnyView(
                ContentView()
                    .environmentObject(store)
                    .frame(width: Self.popoverWidth)
            )
        )
        super.init()
        configurePopover()
        configureMenu()
        configureButton()
        bindStore()
        updateStatusImage()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = hostingController
        updatePopoverSize()
    }

    private func configureMenu() {
        menu.addItem(
            withTitle: "Quit RAMbo",
            action: #selector(quitApp),
            keyEquivalent: ""
        )
        menu.items.first?.target = self
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func bindStore() {
        store.$systemSample
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusImage()
            }
            .store(in: &cancellables)

        store.$processes
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updatePopoverSize()
            }
            .store(in: &cancellables)
    }

    private func updateStatusImage() {
        statusItem.button?.image = makeStatusImage(for: store.systemSample)
    }

    private func updatePopoverSize() {
        let view = hostingController.view
        view.layoutSubtreeIfNeeded()
        let fittingSize = view.fittingSize
        let height = min(max(120, ceil(fittingSize.height)), Self.maxPopoverHeight)
        popover.contentSize = NSSize(width: Self.popoverWidth, height: height)
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(relativeTo: sender)
            return
        }

        switch event.type {
        case .rightMouseUp:
            showContextMenu()
        default:
            togglePopover(relativeTo: sender)
        }
    }

    private func togglePopover(relativeTo button: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showContextMenu() {
        popover.performClose(nil)
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

private func makeStatusImage(for sample: SystemSample) -> NSImage {
    let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
    let textAttributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.black,
    ]

    let cpuText = NSAttributedString(string: sample.cpuPercentText, attributes: textAttributes)
    let ramText = NSAttributedString(string: sample.memoryPercentText, attributes: textAttributes)

    let cpuTextSize = cpuText.size()
    let ramTextSize = ramText.size()
    let iconSize = NSSize(width: 12, height: 12)
    let spacing: CGFloat = 3
    let groupSpacing: CGFloat = 6
    let paddingX: CGFloat = 1
    let height: CGFloat = 16
    let width = paddingX * 2 + iconSize.width + spacing + cpuTextSize.width + groupSpacing + iconSize.width + spacing + ramTextSize.width

    return makeTemplateImage(size: NSSize(width: ceil(width), height: height)) { rect in
        var cursorX = paddingX
        let iconY = floor((rect.height - iconSize.height) / 2)
        let textY = floor((rect.height - cpuTextSize.height) / 2) - 0.5

        RAMboApp.cpuIcon.draw(in: NSRect(x: cursorX, y: iconY, width: iconSize.width, height: iconSize.height))
        cursorX += iconSize.width + spacing

        cpuText.draw(at: NSPoint(x: cursorX, y: textY))
        cursorX += cpuTextSize.width + groupSpacing

        RAMboApp.ramIcon.draw(in: NSRect(x: cursorX, y: iconY, width: iconSize.width, height: iconSize.height))
        cursorX += iconSize.width + spacing

        ramText.draw(at: NSPoint(x: cursorX, y: textY))
    }
}

private func makeCPUMenuBarIcon() -> NSImage {
    makeTemplateImage(size: NSSize(width: 12, height: 12)) { rect in
        let outer = NSBezierPath(roundedRect: rect.insetBy(dx: 2.5, dy: 2.5), xRadius: 1.5, yRadius: 1.5)
        outer.lineWidth = 1.2
        outer.stroke()

        let inner = NSBezierPath(roundedRect: rect.insetBy(dx: 4.4, dy: 4.4), xRadius: 1, yRadius: 1)
        inner.lineWidth = 1
        inner.stroke()

        let pinLength: CGFloat = 1.4
        let pinPositions: [CGFloat] = [3.2, 5.1, 6.9, 8.8]

        for x in pinPositions {
            strokeLine(from: NSPoint(x: x, y: 0.8), to: NSPoint(x: x, y: 0.8 + pinLength))
            strokeLine(from: NSPoint(x: x, y: 11.2), to: NSPoint(x: x, y: 11.2 - pinLength))
            strokeLine(from: NSPoint(x: 0.8, y: x), to: NSPoint(x: 0.8 + pinLength, y: x))
            strokeLine(from: NSPoint(x: 11.2, y: x), to: NSPoint(x: 11.2 - pinLength, y: x))
        }
    }
}

private func makeRAMMenuBarIcon() -> NSImage {
    makeTemplateImage(size: NSSize(width: 12, height: 12)) { rect in
        let moduleRects = [
            NSRect(x: 1.4, y: 3.1, width: 2.1, height: 5.8),
            NSRect(x: 4.95, y: 2.1, width: 2.1, height: 7.8),
            NSRect(x: 8.5, y: 3.1, width: 2.1, height: 5.8),
        ]

        for moduleRect in moduleRects {
            let module = NSBezierPath(roundedRect: moduleRect, xRadius: 0.8, yRadius: 0.8)
            module.lineWidth = 1.4
            module.stroke()

            let lineX = moduleRect.midX
            strokeLine(
                from: NSPoint(x: lineX, y: moduleRect.minY + 1.1),
                to: NSPoint(x: lineX, y: moduleRect.maxY - 1.1)
            )
        }
    }
}

private func makeTemplateImage(size: NSSize, drawing: (NSRect) -> Void) -> NSImage {
    let image = NSImage(size: size)
    image.lockFocus()
    defer { image.unlockFocus() }

    NSColor.black.setStroke()
    drawing(NSRect(origin: .zero, size: size))
    image.isTemplate = true
    return image
}

private func strokeLine(from start: NSPoint, to end: NSPoint) {
    let path = NSBezierPath()
    path.lineWidth = 1
    path.move(to: start)
    path.line(to: end)
    path.stroke()
}
