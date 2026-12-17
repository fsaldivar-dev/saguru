import AppKit
import ApplicationServices
import SwiftUI

/// The app that shows the simulators: the Simulator, or Device Hub, which took its place in Xcode 27.
enum SimulatorApp {
    /// Process names, as the window server reports them.
    static let names: Set<String> = ["Simulator", "Device Hub"]
    static let bundleIDs: Set<String> = ["com.apple.iphonesimulator", "com.apple.dt.Devices"]
    /// The process whose window the panel is attached to. It comes from the window server: looked up by its
    /// bundle identifier, Device Hub is found but with -1 as its process.
    static var pid: pid_t?
}

/// Reads the Simulator's window through the Accessibility API. Only the design tools need it:
/// it is the one way to learn exactly where the device screen sits inside the window.
enum SimulatorAX {
    static var trusted: Bool { AXIsProcessTrusted() }

    static func requestAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute), let size = attribute(element, kAXSizeAttribute) else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

    /// Moves the Simulator window found at `windowFrame` (top-left screen coordinates) to another place.
    /// Returns false when Saguru may not, or the window is not there.
    @discardableResult
    static func move(windowAt windowFrame: CGRect, to origin: CGPoint) -> Bool {
        guard let window = element(at: windowFrame) else { return false }
        var point = origin
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) == .success
    }

    /// The Simulator window at `windowFrame` (top-left screen coordinates).
    private static func element(at windowFrame: CGRect) -> AXUIElement? {
        guard trusted, let pid = SimulatorApp.pid else { return nil }
        let windows = (attribute(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement]) ?? []
        return windows.first { window in
            guard let frame = frame(window) else { return false }
            return abs(frame.minX - windowFrame.minX) < 3 && abs(frame.minY - windowFrame.minY) < 3
                && abs(frame.width - windowFrame.width) < 3
        }
    }

    /// The device's screen inside a window: a child of the Simulator's windows, some levels down in Device Hub's.
    static func content(of window: AXUIElement) -> AXUIElement? {
        var level = [window]
        for _ in 0..<8 where !level.isEmpty {
            // Only groups lead to it: the list of devices, the inspector and the toolbar are not gone through.
            level = level.flatMap { (attribute($0, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
                .filter { [kAXGroupRole, kAXSplitGroupRole].contains(attribute($0, kAXRoleAttribute) as? String ?? "") }
            if let found = level.first(where: { (attribute($0, kAXSubroleAttribute) as? String) == "iOSContentGroup" }) { return found }
        }
        return nil
    }

    // MARK: Device Hub's two windows

    /// Whether the window at `windowFrame` is Device Hub's large one (list of devices and inspector) rather than
    /// the compact one, with just the device. nil when it cannot be told: no permission, or not there yet.
    static func isHubLarge(at windowFrame: CGRect) -> Bool? {
        guard let window = element(at: windowFrame), let name = attribute(window, kAXIdentifierAttribute) as? String else { return nil }
        return name.contains("DeviceManagementWindow")
    }

    /// Presses the button of Device Hub's large window that changes it for the compact one.
    /// Returns false when Saguru may not, or the button is not there. Device Hub takes a while to answer, so it
    /// is pressed off the main thread: the panel is already moving meanwhile.
    static func compactHub(at windowFrame: CGRect) -> Bool {
        guard let window = element(at: windowFrame) else { return false }
        for bar in (attribute(window, kAXChildrenAttribute) as? [AXUIElement]) ?? []
            where (attribute(bar, kAXRoleAttribute) as? String) == kAXToolbarRole {
            for button in (attribute(bar, kAXChildrenAttribute) as? [AXUIElement]) ?? []
                where (attribute(button, kAXHelpAttribute) as? String)?.localizedCaseInsensitiveContains("compact") == true {
                DispatchQueue.global(qos: .userInteractive).async { AXUIElementPerformAction(button, kAXPressAction as CFString) }
                return true
            }
        }
        return false
    }

    /// Title of the Simulator window at `windowFrame`.
    static func title(at windowFrame: CGRect) -> String? {
        element(at: windowFrame).map { (attribute($0, kAXTitleAttribute) as? String) ?? "" }
    }

    /// Title and device-screen rectangle (top-left screen coordinates) of the Simulator window at `windowFrame`.
    static func window(at windowFrame: CGRect) -> (title: String, screen: CGRect?)? {
        guard let window = element(at: windowFrame) else { return nil }
        return ((attribute(window, kAXTitleAttribute) as? String) ?? "", content(of: window).flatMap(Self.frame))
    }
}

/// Drawn exactly over the device screen: the design image, the grid and the rulers.
struct OverlayView: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let pointsWide = landscape ? max(model.screenPoints.width, model.screenPoints.height)
                                       : min(model.screenPoints.width, model.screenPoints.height)
            let scale = geo.size.width / max(pointsWide, 1)
            ZStack(alignment: .topLeading) {
                if let picture = model.splitPicture {
                    // The picture covers the left of the divider; the live app shows on the right.
                    let x = geo.size.width * model.splitPosition
                    Image(nsImage: picture)
                        .resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .mask(alignment: .leading) { Rectangle().frame(width: x) }
                    if let freeze = model.freezeImage {
                        // The live side, held still while the other side is being retaken.
                        Image(nsImage: freeze)
                            .resizable()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .mask(alignment: .trailing) { Rectangle().frame(width: geo.size.width - x) }
                    }
                    Rectangle().fill(.white)
                        .frame(width: 2, height: geo.size.height)
                        .shadow(color: .black.opacity(0.5), radius: 3)
                        .offset(x: x - 1)
                }
                if model.gridOn {
                    Canvas { context, size in
                        // Layout columns under the fine grid.
                        if model.gridColumns > 0 {
                            let margin = model.gridMargin * scale, gutter = model.gridGutter * scale
                            let count = CGFloat(model.gridColumns)
                            let width = (size.width - margin * 2 - gutter * (count - 1)) / count
                            if width > 0 {
                                for index in 0..<model.gridColumns {
                                    let x = margin + CGFloat(index) * (width + gutter)
                                    context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)), with: .color(.pink.opacity(0.13)))
                                }
                            }
                        }
                        let step = model.gridSpacing * scale
                        guard step >= 3 else { return }
                        var path = Path()
                        var x = step
                        while x < size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                        var y = step
                        while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                        context.stroke(path, with: .color(.red.opacity(0.28)), lineWidth: 0.5)
                    }
                }
                if model.measuring {
                    rulers(size: geo.size, scale: scale)
                }
                ForEach(model.axMarks + model.gridMarks) { mark in
                    let rect = CGRect(x: mark.rect.minX * geo.size.width, y: mark.rect.minY * geo.size.height,
                                      width: mark.rect.width * geo.size.width, height: mark.rect.height * geo.size.height)
                    let color: Color = {
                        switch mark.tone {
                        case .accent: return Color(nsColor: .systemBlue)
                        case .warning: return Color(nsColor: .systemOrange)
                        case .good: return Color(nsColor: .systemGreen)
                        case .measure: return Color(nsColor: .systemPink)
                        }
                    }()
                    if mark.tone == .measure {
                        // A distance: a line with its value beside it.
                        Rectangle().fill(color).frame(width: max(rect.width, 1), height: max(rect.height, 1))
                            .offset(x: rect.minX, y: rect.minY)
                    } else {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(color.opacity(mark.strong ? 0.22 : 0))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(mark.strong ? 1 : 0.8), lineWidth: mark.strong ? 2.5 : 1))
                            .frame(width: max(rect.width, 2), height: max(rect.height, 2))
                            .offset(x: rect.minX, y: rect.minY)
                    }
                    if let text = mark.number.map({ "\($0)" }) ?? mark.label {
                        Text(tr(text))
                            .font(.system(size: mark.tone == .measure ? 9 : 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(color, in: Capsule())
                            .fixedSize()
                            .offset(x: mark.tone != .measure ? rect.minX + 2 : (rect.width > rect.height ? rect.midX - 8 : rect.maxX + 3),
                                    y: mark.tone != .measure ? rect.minY + 2 : (rect.width > rect.height ? rect.minY - 15 : rect.midY - 7))
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius(geo.size), style: .continuous))
            .allowsHitTesting(false)
        }
    }

    /// Approximates the display's rounded corners, which the device profile does not publish:
    /// edge-to-edge phones are tall and very round, iPads slightly round, home-button phones square.
    private func cornerRadius(_ size: CGSize) -> CGFloat {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        let ratio = long / max(short, 1)
        return ratio > 2 ? short * 0.15 : (ratio < 1.6 ? short * 0.025 : 0)
    }

    @ViewBuilder
    private func rulers(size: CGSize, scale: CGFloat) -> some View {
        ForEach(Array(model.guides.enumerated()), id: \.offset) { _, guide in
            crosshair(at: guide, size: size, scale: scale, color: .orange.opacity(0.9))
        }
        if let cursor = model.cursor {
            crosshair(at: cursor, size: size, scale: scale, color: Color(nsColor: .systemBlue))
            let last = model.guides.last
            let label = last.map { "\(Int(cursor.x)), \(Int(cursor.y))   Δ \(Int(abs(cursor.x - $0.x))) × \(Int(abs(cursor.y - $0.y)))" }
                ?? "\(Int(cursor.x)), \(Int(cursor.y))"
            Text(tr(label))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
                .foregroundStyle(.white)
                .fixedSize()
                .position(x: min(max(cursor.x * scale + 70, 76), size.width - 76),
                          y: min(max(cursor.y * scale - 18, 12), size.height - 12))
        }
    }

    private func crosshair(at point: CGPoint, size: CGSize, scale: CGFloat, color: Color) -> some View {
        Path { path in
            path.move(to: CGPoint(x: point.x * scale, y: 0))
            path.addLine(to: CGPoint(x: point.x * scale, y: size.height))
            path.move(to: CGPoint(x: 0, y: point.y * scale))
            path.addLine(to: CGPoint(x: size.width, y: point.y * scale))
        }
        .stroke(color, lineWidth: 1)
    }
}

/// The round handle on the split's divider. It lives in its own small window, the only part of the
/// split that takes the mouse; everywhere else clicks still reach the app.
struct SplitHandle: View {
    @ObservedObject var model: PanelModel
    @State private var start: (mouse: CGFloat, position: Double)?

    var body: some View {
        Image(systemName: "arrow.left.and.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(Color(red: 0.2, green: 0.2, blue: 0.22), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 2))
            .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
            .padding(6)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    // The window follows the divider, so the drag is measured on the screen, not in the view.
                    let mouse = NSEvent.mouseLocation.x
                    let begin = start ?? (mouse, model.splitPosition)
                    start = begin
                    let moved = Double((mouse - begin.mouse) / max(model.splitWidth, 1))
                    model.splitPosition = min(max(begin.position + moved, 0), 1)
                }
                .onEnded { _ in start = nil })
            .help("Arrastra para comparar")
            .accessibilityLabel("Divisor de la comparación")
    }
}
