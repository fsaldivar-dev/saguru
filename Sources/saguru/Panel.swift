import AppKit
import SwiftUI

private func makePanel<Content: View>(_ view: Content) -> (NSPanel, NSHostingView<Content>) {
    let hosting = NSHostingView(rootView: view)
    // Borderless panels never become key, so clicking the rail leaves keyboard focus in the Simulator.
    let panel = NSPanel(contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.isMovable = false
    // A window stays on the desktop (Space) where it was first shown. The Simulator may be on any of them,
    // or be moved, so these panels exist on all desktops and are simply hidden where it is not in view.
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = hosting
    return (panel, hosting)
}

/// Keeps the rail (and the toast and design overlay) glued to the frontmost Simulator window.
final class PanelController: NSObject, NSApplicationDelegate {
    private let model = PanelModel()
    private var rail: NSPanel!
    private var railHost: NSHostingView<RailView>!
    private var toast: NSPanel!
    private var toastHost: NSHostingView<ToastView>!
    private var overlay: NSPanel!
    private var handle: NSPanel!
    private var drawer: NSPanel!
    private var drawerHost: NSHostingView<DrawerView>!
    private var backdrop: NSPanel!
    private var shownTool: Tool?
    private var toastText = ""
    private var timer: Timer?
    private var tick = 0
    private var lastChange = Date.distantPast
    private var sim: SimWindow?
    private var screenOffset: CGRect?
    private var floating = false
    private var optionWasDown = false

    /// Device Hub shows its large window (list of devices and inspector), which leaves no room for the panel.
    private var hubLarge = false
    /// Which windows are large, by number, so macOS is asked once for each.
    private var knownLarge: [Int: Bool] = [:]
    /// Until when the panel waits for Device Hub's compact window before unfolding beside it.
    private var compactDeadline: Date?
    /// Where Device Hub's compact window was last at rest. It comes back there, so the panel goes straight to
    /// its place instead of after every frame of Device Hub's own animation.
    private var restingCompact: SimWindow?
    /// Tells when Device Hub (the process `watched`) opens a window.
    private var watcher: AXObserver?
    private var watched: pid_t = 0
    /// The window the panel hangs off and since when, to tell one that is still being animated.
    private var attached = (number: 0, since: Date.distantPast)

    // The panel slides out from behind the Simulator, while the button fades and the tray stretches.
    /// 0 folded, 1 unfolded.
    private var reveal: CGFloat = 0
    private var unfolded = false
    private var ease: Ease?
    private var link: CADisplayLink?
    /// Where each piece ends up.
    private var drawerRest = NSRect.zero, railRest = NSRect.zero, trayRest = NSRect.zero
    /// Towards the Simulator from the panel: -1 left, 1 right, 0 when it covers the screen and does not slide.
    private var slideSide: CGFloat = -1

    private struct Ease {
        var start: CFTimeInterval?
        var progress: CGFloat = 0
        let reveal: CGFloat, tray: NSRect, rail: NSRect?
    }

    private struct SimWindow: Equatable {
        let number: Int
        let pid: pid_t
        let isHub: Bool
        /// Device name as the window server reports it ("iPhone 17"); empty if macOS withholds it.
        var title = ""
        /// Top-left origin (what the window server and Accessibility use).
        var topLeft: CGRect
        /// Bottom-left origin (what AppKit uses).
        var frame: CGRect

        func placed(like other: SimWindow) -> SimWindow {
            var copy = self
            copy.topLeft = other.topLeft
            copy.frame = other.frame
            return copy
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NetworkWindow.installEditMenu()
        // The Simulator's chrome is dark in both system appearances; popovers, menus and dialogs follow it.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        (rail, railHost) = makePanel(RailView(model: model))
        (toast, toastHost) = makePanel(ToastView(text: ""))
        toast.ignoresMouseEvents = true
        (overlay, _) = makePanel(OverlayView(model: model))
        // The design overlay is only ever drawn over the Simulator: it never takes its clicks.
        overlay.ignoresMouseEvents = true
        (handle, _) = makePanel(SplitHandle(model: model))
        // The docked panel takes the keyboard (its forms have text fields), so it is a window that can be key.
        let host = NSHostingView(rootView: DrawerView(model: model))
        let drawer = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        drawer.isOpaque = false
        drawer.backgroundColor = .clear
        drawer.hasShadow = true
        drawer.hidesOnDeactivate = false
        drawer.isMovable = false
        drawer.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        drawer.contentView = host
        self.drawer = drawer
        drawerHost = host
        (backdrop, _) = makePanel(BackdropView())
        backdrop.ignoresMouseEvents = true
        // The tray sits below the docked panel (which itself sits below the device), so it never covers the panel.
        backdrop.level = .normal
        // Folding and unfolding move these three together (see apply()): macOS adds nothing of its own.
        [rail, drawer, backdrop].forEach { $0?.animationBehavior = .none }
        // Developer builds lose the Accessibility permission whenever the signature changes, so it is
        // asked for at every launch that does not have it. macOS applies it after a relaunch.

        model.restoreInterruptedAppearances()
        model.refreshDevices()
        _ = model.keptWatch
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Polls fast while the Simulator window is moving and slowly otherwise.
    private func step() {
        tick += 1
        let moving = Date().timeIntervalSince(lastChange) < 1.5
        let every = sim == nil ? 20 : (moving || model.measuring || model.split != nil ? 1 : 6)
        if tick % every == 0 || model.openTool != shownTool { follow() }
        if tick % 240 == 0 { model.refreshDevices() }
        if tick % 60 == 0 { model.checkAgent() }
        updateToast()
    }

    private func follow() {
        guard let found = Self.simulatorWindow(ignoring: [rail.windowNumber, toast.windowNumber, overlay.windowNumber, handle.windowNumber, drawer.windowNumber, backdrop.windowNumber]) else {
            if sim != nil, !NSApp.isActive {
                // Keep the rail while one of our own popovers or dialogs is in use.
                sim = nil
                rest()
                attached.number = 0
                [rail, toast, overlay, handle, drawer, backdrop].forEach { $0?.orderOut(nil) }
                shownTool = nil
            }
            return
        }
        let (actual, above, anchor, under) = found
        SimulatorApp.pid = actual.pid
        if actual.isHub, watched != actual.pid, SimulatorAX.trusted { watch(actual.pid) }
        let changedWindow = attached.number != 0 && attached.number != actual.number
        if attached.number != actual.number { attached = (actual.number, Date()) }
        guard let window = takeTurns(actual) else { return }
        model.simulatorWindow = window.topLeft
        if sim == nil { model.refreshDevices() }
        if window != sim, window.number != sim?.number {
            // With several simulators open, the panel acts on the one it is attached to. macOS only tells
            // which simulator a window shows to apps with Accessibility (or Screen Recording) permission.
            if !window.title.isEmpty {
                model.select(windowTitle: window.title)
            } else if let title = SimulatorAX.title(at: actual.topLeft) {
                model.select(windowTitle: title)
            }
            model.knowsWindowDevice = !window.title.isEmpty || SimulatorAX.trusted
        }
        if window != sim {
            if window.topLeft.size != sim?.topLeft.size { screenOffset = nil }
            sim = window
            lastChange = Date()
        }

        // Rail: right of the window, or left when it would fall off the screen.
        let size = railHost.fittingSize
        let gap: CGFloat = 6
        let screen = NSScreen.screens.first { $0.frame.intersects(window.frame) } ?? NSScreen.main
        var x = window.frame.maxX + gap
        if let visible = screen?.visibleFrame, x + size.width > visible.maxX, window.frame.minX - gap - size.width >= visible.minX {
            x = window.frame.minX - gap - size.width
        }
        let onRight = x >= window.frame.midX
        let open = model.openTool != nil
        // Unfolding, the button fades where it was pressed.
        if !open { railRest = NSRect(x: x, y: window.frame.maxY - size.height, width: size.width, height: size.height) }
        if open != unfolded {
            unfolded = open
            startEase()
        } else if changedWindow, ease == nil {
            startEase()
        }

        // Sit directly above the Simulator in the window stack, so other apps cover both together.
        // While the Simulator (or Saguru) is the front app, our windows simply float: nothing is
        // reordered around the user's clicks. Behind another app they drop to the normal level and are
        // tucked just above the Simulator window, so that app covers both together.
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let shouldFloat = front.map(SimulatorApp.bundleIDs.contains) == true || NSApp.isActive
        if shouldFloat != floating {
            floating = shouldFloat
            [rail, toast, overlay, handle].forEach { $0?.level = shouldFloat ? .floating : .normal }
        }
        // Unfolded, the panel carries the tools and the button steps aside.
        if !open {
            if !rail.isVisible {
                rail.alphaValue = 1 - reveal
                rail.orderFrontRegardless()
            }
            if !floating, !above.contains(rail.windowNumber) { rail.order(.above, relativeTo: window.number) }
        }
        followDrawer(window, onRight: onRight, screen: screen, above: above, anchor: anchor, under: under)
        followOverlay(window, isAbove: floating || above.contains(overlay.windowNumber))
    }

    /// Has macOS tell when Device Hub opens a window, so that the panel moves along with it instead of at the
    /// next look at the windows, which are few while nothing moves.
    private func watch(_ pid: pid_t) {
        if let watcher { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(watcher), .commonModes) }
        watched = pid
        watcher = nil
        var made: AXObserver?
        let opened: AXObserverCallback = { _, _, _, me in
            guard let me else { return }
            let panel = Unmanaged<PanelController>.fromOpaque(me).takeUnretainedValue()
            panel.lastChange = Date()
            panel.follow()
        }
        guard AXObserverCreate(pid, opened, &made) == .success, let made else { return }
        AXObserverAddNotification(made, AXUIElementCreateApplication(pid), kAXWindowCreatedNotification as CFString,
                                  Unmanaged.passUnretained(self).toOpaque())
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
        watcher = made
    }

    /// Device Hub and the panel take turns at being large: when Device Hub grows the panel folds, and when the
    /// panel unfolds Device Hub goes back to its compact window. Returns the window to lay the panel out beside,
    /// or nil while waiting for it.
    private func takeTurns(_ window: SimWindow) -> SimWindow? {
        guard window.isHub else { return window }
        let large = isLarge(window)
        if large != hubLarge {
            hubLarge = large
            if large, model.openTool != nil || shownExpanded {
                model.openTool = nil
                // The compact window is gone: there is nothing to put back where it was.
                model.expanded = false
                shownExpanded = false
                restoreTo = nil
            }
        }
        guard large else {
            compactDeadline = nil
            // Device Hub brings the compact window in with a bounce, and to where it was.
            guard Date().timeIntervalSince(attached.since) < 0.9 else {
                restingCompact = window
                return window
            }
            if let resting = restingCompact, Self.close(resting.topLeft, window.topLeft) { return window.placed(like: resting) }
            return window
        }
        guard model.openTool != nil else {
            compactDeadline = nil
            return window
        }
        if compactDeadline == nil, SimulatorAX.compactHub(at: window.topLeft) {
            compactDeadline = Date().addingTimeInterval(2)
        }
        if let compactDeadline, Date() < compactDeadline {
            lastChange = Date()
            return restingCompact.map(window.placed)
        }
        // Device Hub stays large (Saguru may not press its button): the panel only unfolds if it fits beside it.
        let visible = NSScreen.screens.first { $0.frame.intersects(window.frame) }?.visibleFrame ?? window.frame
        let room = railRest.minX >= window.frame.midX ? visible.maxX - window.frame.maxX : window.frame.minX - visible.minX
        if room < 606 {
            model.openTool = nil
            model.say(SimulatorAX.trusted ? "Compacta Device Hub para abrir Saguru."
                                          : "Compacta Device Hub para abrir Saguru. Con el permiso de Accesibilidad lo hace solo.")
        }
        return window
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 60 && abs(a.minY - b.minY) < 60 && abs(a.width - b.width) < 60 && abs(a.height - b.height) < 60
    }

    // MARK: Folding and unfolding

    /// Starts moving every piece from where it is now to its place.
    private func startEase() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return rest() }
        ease = Ease(reveal: reveal, tray: backdrop.frame, rail: rail.isVisible ? rail.frame : nil)
        guard link == nil, let screen = rail.screen ?? NSScreen.main else { return }
        let link = screen.displayLink(target: self, selector: #selector(advance))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        guard var ease else { return rest() }
        // Counted from the first frame shown, so that drawing a tool for the first time does not eat into it.
        let start = ease.start ?? link.timestamp
        ease.start = start
        let time = min((link.timestamp - start) / 0.28, 1)
        ease.progress = 1 - pow(1 - time, 3)
        reveal = ease.reveal + ((unfolded ? 1 : 0) - ease.reveal) * ease.progress
        self.ease = ease
        if time >= 1 { rest() }
        apply()
    }

    /// Ends the movement with every piece in its place.
    private func rest() {
        ease = nil
        link?.invalidate()
        link = nil
        unfolded = model.openTool != nil
        reveal = unfolded ? 1 : 0
    }

    /// Puts the button, the panel and the tray where they belong at this point of the movement.
    private func apply() {
        func between(_ from: NSRect, _ to: NSRect) -> NSRect {
            guard let progress = ease?.progress else { return to }
            func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (a + (b - a) * progress).rounded() }
            return NSRect(x: mix(from.minX, to.minX), y: mix(from.minY, to.minY), width: mix(from.width, to.width), height: mix(from.height, to.height))
        }
        let railFrame = between(ease?.rail ?? railRest, railRest)
        if rail.frame != railFrame { rail.setFrame(railFrame, display: true) }
        if rail.alphaValue != 1 - reveal { rail.alphaValue = 1 - reveal }
        if reveal >= 1, rail.isVisible { rail.orderOut(nil) }

        if reveal > 0 || unfolded {
            let frame = drawerRest.offsetBy(dx: ((1 - reveal) * 56 * slideSide).rounded(), dy: 0)
            if drawer.frame != frame { drawer.setFrame(frame, display: true) }
            if drawer.alphaValue != reveal { drawer.alphaValue = reveal }
        } else if drawer.isVisible {
            drawer.orderOut(nil)
            model.closingTool = nil
        }

        let tray = between(ease?.tray ?? trayRest, trayRest)
        if backdrop.frame != tray { backdrop.setFrame(tray, display: true) }
    }

    private func isLarge(_ window: SimWindow) -> Bool {
        guard window.isHub else { return false }
        if let known = knownLarge[window.number] { return known }
        // Just opened, Device Hub is busy with its animation and slow to answer: a window this much wider than
        // the compact one is the large one.
        if let resting = restingCompact, Date().timeIntervalSince(attached.since) < 0.9,
           window.topLeft.width > resting.topLeft.width * 1.6 { return true }
        if let large = SimulatorAX.isHubLarge(at: window.topLeft) {
            knownLarge[window.number] = large
            return large
        }
        // Without the permission only the size tells: the compact window is little more than the device.
        return window.topLeft.width >= 700 && window.topLeft.height >= 500
    }

    /// The docked panel sits beyond the rail, as tall as the Simulator window, and the tray goes behind all three.
    private var shownExpanded = false
    /// Where the Simulator's window was (top-left coordinates) before the panel was expanded.
    private var restoreTo: CGPoint?

    private func followDrawer(_ window: SimWindow, onRight railOnRight: Bool, screen: NSScreen?, above: Set<Int>, anchor: Int, under: [Int]) {
        var docked = false
        let gap: CGFloat = 6
        var united = window.frame
        let visible = screen?.visibleFrame ?? window.frame
        // Only an open panel can be expanded: folded, the Simulator goes back where it was.
        let expanded = model.expanded && model.openTool != nil
        if expanded != shownExpanded {
            let screenTop = NSScreen.screens.first?.frame.maxY ?? visible.maxY
            if expanded {
                restoreTo = window.topLeft.origin
                SimulatorAX.move(windowAt: window.topLeft, to: CGPoint(x: visible.minX + 18, y: screenTop - visible.maxY + 14))
            } else if let restoreTo {
                SimulatorAX.move(windowAt: window.topLeft, to: restoreTo)
                self.restoreTo = nil
            }
        }
        if model.openTool != nil {
            let room = railOnRight ? visible.maxX - window.frame.maxX - gap - 10 : window.frame.minX - gap - 10 - visible.minX
            let width = min(drawerHost.fittingSize.width, max(room, 320))
            let height = max(window.frame.height, 360)
            let x = railOnRight ? window.frame.maxX + gap : window.frame.minX - gap - width
            // Expanded, Saguru takes the whole screen with the Simulator set into it: the Simulator goes to
            // the left edge and the tools fill everything beside it. Its old place is kept to put it back.
            var target = NSRect(x: x, y: window.frame.maxY - height, width: width, height: height)
            if expanded {
                // Beside the Simulator wherever it is (it may not have been allowed to move), on its roomier side.
                let onRight = visible.maxX - window.frame.maxX >= window.frame.minX - visible.minX
                let from = onRight ? window.frame.maxX + gap : visible.minX + 14
                let to = onRight ? visible.maxX - 14 : window.frame.minX - gap
                target = NSRect(x: from, y: visible.minY + 14, width: max(to - from, 320), height: visible.height - 28)
            }
            if expanded != shownExpanded, drawer.isVisible, ease == nil {
                // The change of size is shown as one; following the Simulator's window as it is dragged is not.
                drawer.setFrame(target, display: true, animate: true)
            }
            drawerRest = target
            slideSide = expanded ? 0 : (railOnRight ? -1 : 1)
            apply()
            if model.openTool != shownTool {
                // Typing in a form needs Saguru to be the active app and the panel its key window.
                NSApp.activate(ignoringOtherApps: true)
                drawer.makeKeyAndOrderFront(nil)
            } else if !drawer.isVisible {
                drawer.orderFrontRegardless()
            }
            // Docked, the panel sits just under the Simulator's windows: under the device, and under whatever
            // else of the Simulator's is in front of it, above all its post-capture thumbnail (right-click →
            // save as GIF), which must show on top of the panel. Just under, and no lower: the window of another
            // app that the Simulator is in front of must not cover the panel.
            // Expanded, it is a full-screen takeover and floats above with the rest.
            if expanded {
                let level: NSWindow.Level = floating ? .floating : .normal
                if drawer.level != level { drawer.level = level }
                if !floating, !above.contains(drawer.windowNumber) { drawer.order(.above, relativeTo: window.number) }
            } else {
                docked = true
                if drawer.level != .normal { drawer.level = .normal }
                if under.first != drawer.windowNumber { drawer.order(.below, relativeTo: anchor) }
            }
            // The tray behind both: around the two of them, or the whole screen when expanded.
            united = expanded ? visible.insetBy(dx: 12, dy: 12) : united.union(target)
        } else {
            // Until it is out of sight the panel stays over the tray.
            docked = drawer.isVisible
            united = united.union(railRest)
        }
        shownExpanded = expanded
        let changed = model.openTool != shownTool
        shownTool = model.openTool

        trayRest = united.insetBy(dx: -8, dy: -8)
        apply()
        // The tray is the lowest of the lot: under the docked panel, or else just under the Simulator's windows.
        let wanted = docked ? [drawer.windowNumber, backdrop.windowNumber] : [backdrop.windowNumber]
        if !backdrop.isVisible || changed || Array(under.prefix(wanted.count)) != wanted {
            backdrop.order(.below, relativeTo: docked ? drawer.windowNumber : anchor)
        }
    }

    private func followOverlay(_ window: SimWindow, isAbove: Bool) {
        if SimulatorAX.trusted, model.needsOverlay || tick % 60 == 0 {
            if !model.needsOverlay {
                if let title = SimulatorAX.title(at: window.topLeft) { model.select(windowTitle: title) }
            } else if screenOffset == nil || tick % 30 == 0, let info = SimulatorAX.window(at: window.topLeft) {
                if tick % 60 == 0 || screenOffset == nil { model.select(windowTitle: info.title) }
                screenOffset = info.screen.map { $0.offsetBy(dx: -window.topLeft.minX, dy: -window.topLeft.minY) }
            }
        }
        guard model.needsOverlay, let offset = screenOffset else {
            if overlay.isVisible { overlay.orderOut(nil) }
            if handle.isVisible { handle.orderOut(nil) }
            return
        }
        let frame = NSRect(x: window.frame.minX + offset.minX, y: window.frame.maxY - offset.minY - offset.height,
                           width: offset.width, height: offset.height)
        if overlay.frame != frame { overlay.setFrame(frame, display: true) }
        if !overlay.isVisible { overlay.orderFrontRegardless() }
        if !isAbove { overlay.order(.above, relativeTo: window.number) }

        if model.splitPicture != nil {
            model.splitWidth = frame.width
            let size = handle.frame.size
            let spot = NSPoint(x: frame.minX + frame.width * model.splitPosition - size.width / 2,
                               y: frame.minY + frame.height * 0.22 - size.height / 2)
            if handle.frame.origin != spot { handle.setFrameOrigin(spot) }
            if !handle.isVisible { handle.orderFrontRegardless() }
            if !floating { handle.order(.above, relativeTo: overlay.windowNumber) }
        } else if handle.isVisible {
            handle.orderOut(nil)
        }

        if model.measuring {
            let mouse = NSEvent.mouseLocation
            let landscape = frame.width > frame.height
            let points = model.screenPoints
            let wide = landscape ? max(points.width, points.height) : min(points.width, points.height)
            let scale = frame.width / max(wide, 1)
            let cursor: CGPoint? = frame.contains(mouse)
                ? CGPoint(x: ((mouse.x - frame.minX) / scale).rounded(), y: ((frame.maxY - mouse.y) / scale).rounded()) : nil
            if cursor != model.cursor { model.cursor = cursor }
            // Option pins a guide at the cursor; clicks are left alone so the app stays usable.
            let optionDown = NSEvent.modifierFlags.contains(.option)
            if optionDown, !optionWasDown, let cursor { model.guides.append(cursor) }
            optionWasDown = optionDown
        }
    }

    /// The capsule beside the rail: the outcome of the last action, or the name of the hovered button.
    private func updateToast() {
        let text = model.status.isEmpty ? model.hint : model.status
        guard rail.isVisible || drawer.isVisible, !text.isEmpty else {
            if toast.isVisible { toast.orderOut(nil) }
            toastText = ""
            return
        }
        if text != toastText {
            toastText = text
            toastHost.rootView = ToastView(text: text)
        }
        let size = toastHost.fittingSize
        let mouse = NSEvent.mouseLocation
        let frame: NSRect
        if drawer.isVisible {
            // Under the row of tools, below the cursor.
            let x = min(max(mouse.x - size.width / 2, drawer.frame.minX + 8), drawer.frame.maxX - size.width - 8)
            frame = NSRect(x: x, y: drawer.frame.maxY - 46 - size.height, width: size.width, height: size.height)
        } else {
            // Beside the button, on the side away from the Simulator.
            let onRight = rail.frame.minX >= (sim?.frame.midX ?? 0)
            var x = onRight ? rail.frame.maxX + 6 : rail.frame.minX - 6 - size.width
            // Beside a large window there may be no room left on that side.
            if onRight, let visible = rail.screen?.visibleFrame, x + size.width > visible.maxX { x = rail.frame.minX - 6 - size.width }
            frame = NSRect(x: x, y: rail.frame.midY - size.height / 2, width: size.width, height: size.height)
        }
        if toast.frame != frame { toast.setFrame(frame, display: true) }
        if !toast.isVisible { toast.orderFrontRegardless() }
    }

    /// Frontmost on-screen Simulator window, which the panel hangs off. Needs no special permission.
    /// `above` lists which of our own windows are stacked in front of it. `anchor` is the lowest of the Simulator's
    /// windows that sit together just behind it (itself when there is none), and `under` the two windows right
    /// below that one: where the docked panel and the tray belong.
    private static func simulatorWindow(ignoring own: [Int]) -> (SimWindow, above: Set<Int>, anchor: Int, under: [Int])? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var above = Set<Int>()
        let normal = list.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
        for (index, window) in normal.enumerated() {
            let number = window[kCGWindowNumber as String] as? Int ?? 0
            let owner = window[kCGWindowOwnerName as String] as? String ?? ""
            let title = window[kCGWindowName as String] as? String ?? ""
            // Matched by the process name, which macOS always gives; h > 200 and w > 150 keep it to a device screen.
            // Device Hub changes one window for the other by fading the old one: that one no longer counts.
            if SimulatorApp.names.contains(owner), (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.99, let pid = window[kCGWindowOwnerPID as String] as? pid_t,
               let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
               let w = bounds["Width"], let h = bounds["Height"], let x = bounds["X"], let y = bounds["Y"], h > 200, w > 150,
               NSScreen.screens.contains(where: { $0.frame.intersects(CGRect(x: x, y: primaryHeight - y - h, width: w, height: h)) }) {
                let sim = SimWindow(number: number, pid: pid, isHub: owner == "Device Hub", title: title, topLeft: CGRect(x: x, y: y, width: w, height: h),
                                    frame: CGRect(x: x, y: primaryHeight - y - h, width: w, height: h))
                var anchor = number, under: [Int] = [], ownStreak = true
                for lower in normal[(index + 1)...] {
                    let lowerNumber = lower[kCGWindowNumber as String] as? Int ?? 0
                    if ownStreak, lower[kCGWindowOwnerName as String] as? String == owner { anchor = lowerNumber; continue }
                    ownStreak = false
                    under.append(lowerNumber)
                    if under.count == 2 { break }
                }
                return (sim, above, anchor, under)
            }
            if own.contains(number) { above.insert(number) }
        }
        return nil
    }
}
