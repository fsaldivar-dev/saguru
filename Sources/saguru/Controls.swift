import AppKit
import SwiftUI

// The panel's own controls.
//
// The system's small buttons, pop-ups, segmented controls and text fields are grey bezels made for a light window;
// on this dark panel they look like parts of another app. These are the same few things drawn the way the rest of
// the panel is, and every tool uses them: a button is a soft plate, a choice is a plate that opens a menu, a few
// choices side by side are segments, tabs are words with a line under the one in use.

/// A quiet button: a soft plate that lights up under the pointer. `strong` is for the one that matters most.
struct SoftButtonStyle: ButtonStyle {
    var strong = false
    var danger = false

    func makeBody(configuration: Configuration) -> some View { Plate(configuration: configuration, strong: strong, danger: danger) }

    private struct Plate: View {
        let configuration: Configuration
        let strong: Bool
        let danger: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.callout)
                .foregroundStyle(danger ? AnyShapeStyle(Color(nsColor: .systemRed)) : AnyShapeStyle(.white.opacity(strong ? 1 : 0.88)))
                .padding(.horizontal, 10).frame(height: 24)
                .background(strong ? AnyShapeStyle(Color(nsColor: .systemBlue).opacity(configuration.isPressed ? 0.7 : (hovering ? 1 : 0.85)))
                            : AnyShapeStyle(Color.white.opacity(configuration.isPressed ? 0.2 : (hovering ? 0.14 : 0.08))),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// A button that is only its symbol.
struct IconButton: View {
    let symbol: String
    let help: String
    var danger = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                .foregroundStyle(danger && hovering ? AnyShapeStyle(Color(nsColor: .systemRed)) : AnyShapeStyle(.white.opacity(hovering ? 1 : 0.7)))
                .frame(width: 26, height: 24)
                .background(.white.opacity(hovering ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(tr(help))
        .accessibilityLabel(tr(help))
    }
}

/// One line of a menu opened by `MenuPlate`.
struct MenuEntry {
    var title = ""
    var checked = false
    var enabled = true
    var action: (() -> Void)?
    /// A line between groups.
    static let divider = MenuEntry()
}

/// Runs a menu line's action: a menu item needs an object to call.
final class MenuRunner: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run() { action() }
}

/// A plate that opens a menu. A SwiftUI menu draws its own label its way (its tint, its arrow first), so this
/// is a button drawn like the rest of the panel that opens a menu of the system's under itself.
struct MenuPlate: View {
    let title: String
    var color: Color?
    var mono = false
    let entries: () -> [MenuEntry]
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                Text(title).font(mono ? .system(.callout, design: .monospaced).weight(.bold) : .callout).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.7)
            }
            .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.white.opacity(0.88)))
            .padding(.horizontal, 9).frame(height: 24)
            .background(.white.opacity(hovering ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering = $0 }
        .accessibilityAddTraits(.isButton)
    }

    private func open() {
        guard let event = NSApp.currentEvent, let view = event.window?.contentView else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries() {
            guard let action = entry.action else { menu.addItem(.separator()); continue }
            let runner = MenuRunner(action)
            let item = NSMenuItem(title: entry.title, action: #selector(MenuRunner.run), keyEquivalent: "")
            item.target = runner
            // The item keeps its runner alive for as long as the menu is up.
            item.representedObject = runner
            item.state = entry.checked ? .on : .off
            item.isEnabled = entry.enabled
            menu.addItem(item)
        }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}

/// Choosing one of a few: what is chosen, on a soft plate, and the rest in a menu.
struct Choice<Value: Hashable>: View {
    let options: [(value: Value, name: String)]
    @Binding var selection: Value
    var color: Color?
    var mono = false

    var body: some View {
        MenuPlate(title: options.first { $0.value == selection }?.name ?? "", color: color, mono: mono) {
            options.map { option in MenuEntry(title: option.name, checked: option.value == selection) { selection = option.value } }
        }
    }
}

/// A few choices side by side, the chosen one lit: for when all of them are worth seeing at once.
struct Segments<Value: Hashable>: View {
    let options: [(value: Value, name: String)]
    @Binding var selection: Value
    /// Takes the whole width, each choice the same share of it: for a form, where a short row would look lost.
    var fill = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let on = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.name).font(.callout).lineLimit(1)
                        .foregroundStyle(.white.opacity(on ? 1 : 0.65))
                        .padding(.horizontal, fill ? 4 : 10).frame(maxWidth: fill ? .infinity : nil).frame(height: 22)
                        .background(on ? Color(nsColor: .systemBlue).opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fixedSize(horizontal: !fill, vertical: true)
    }
}

/// Tabs as words with a line under the one in use.
struct TabStrip<Value: Hashable>: View {
    let tabs: [(value: Value, name: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 18) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { _, tab in
                let on = tab.value == selection
                Button { selection = tab.value } label: {
                    Text(tab.name).font(.callout.weight(on ? .semibold : .regular)).lineLimit(1)
                        .foregroundStyle(.white.opacity(on ? 1 : 0.6))
                        .padding(.bottom, 6)
                        .overlay(alignment: .bottom) { Rectangle().fill(on ? Color(nsColor: .systemBlue) : .clear).frame(height: 2) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
            Spacer(minLength: 0)
        }
    }
}

/// A switch that says what it switches: a plate with its name, lit while it is on. For the options that sit in
/// a row of buttons, where a checkbox would look like another app's.
struct ChipToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 11, weight: .medium))
                configuration.label.font(.callout).lineLimit(1)
            }
            .foregroundStyle(.white.opacity(configuration.isOn ? 1 : 0.7))
            .padding(.horizontal, 9).frame(height: 24)
            .background(configuration.isOn ? Color(nsColor: .systemBlue).opacity(0.55) : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? [.isSelected] : [])
    }
}

/// A text field as a soft well, in place of the system's bordered one.
struct SoftFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }
}
