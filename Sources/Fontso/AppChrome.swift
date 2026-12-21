import AppKit
import SwiftUI

/// SKETCHY chrome: panels on a grey window, grey selection, labels in the system font. Monochrome throughout.
/// Every colour comes in a dark and a light form and follows the theme chosen in the header.
enum AppChrome {
    static let window = Color(nsColor: windowNS)
    static let panel = Color(nsColor: panelNS)
    static let ink = Color(nsColor: inkNS)
    static let hairline = ink.opacity(0.10)
    static let half = ink.opacity(0.50)
    static let muted = ink.opacity(0.40)
    /// The grey of a selected row, an active segment, or a hovered control.
    static let selection = Color(nsColor: themed(
        dark: NSColor(white: 110 / 255, alpha: 0.4),
        light: NSColor(white: 0, alpha: 0.12)
    ))
    /// The resting grey behind a control.
    static let control = Color(nsColor: themed(
        dark: NSColor(white: 70 / 255, alpha: 0.4),
        light: NSColor(white: 0, alpha: 0.07)
    ))
    /// The grey that stands where the system would put an accent colour.
    static let highlight = Color(nsColor: themed(dark: NSColor(white: 0.82, alpha: 1), light: NSColor(white: 0.25, alpha: 1)))

    /// A colour that is one grey in the dark theme and another in the light one.
    static func themed(dark: NSColor, light: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    static let titleBarHeight: CGFloat = 30
    static let panelRadius: CGFloat = 15
    static let cardRadius: CGFloat = 5
    static let dockRadius: CGFloat = 10
    static let inset: CGFloat = 10
    /// How far the strip of settings floats in from the sides of its pane: further than the cards behind it, so
    /// its edges do not run on with theirs.
    static let dockInset: CGFloat = 30
    /// The open strip between the navigation and the preview. Dragging it sets the navigation's width.
    static let gap: CGFloat = 8

    /// Labels and rows.
    static let textSize: CGFloat = 12
    /// Card headers, dock labels, and the fonts inside an open list. The sketch sets these at 8; 10 stays readable.
    static let smallSize: CGFloat = 10

    static let windowNS = themed(
        dark: NSColor(srgbRed: 45 / 255, green: 45 / 255, blue: 45 / 255, alpha: 1),
        light: NSColor(srgbRed: 214 / 255, green: 214 / 255, blue: 214 / 255, alpha: 1)
    )
    static let panelNS = themed(
        dark: NSColor(srgbRed: 31 / 255, green: 31 / 255, blue: 31 / 255, alpha: 1),
        light: NSColor(srgbRed: 242 / 255, green: 242 / 255, blue: 242 / 255, alpha: 1)
    )
    static let inkNS = themed(
        dark: .white,
        light: NSColor(srgbRed: 31 / 255, green: 31 / 255, blue: 31 / 255, alpha: 1)
    )
    /// The panel under a selected card: the panel, a step towards the ink. Opaque, for views that draw their own ground.
    static let panelSelectedNS = themed(
        dark: NSColor(srgbRed: 63 / 255, green: 63 / 255, blue: 63 / 255, alpha: 1),
        light: NSColor(srgbRed: 213 / 255, green: 213 / 255, blue: 213 / 255, alpha: 1)
    )

    /// The Mac's own typeface, San Francisco, at a fixed size.
    static func type(_ size: CGFloat = textSize, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static var small: Font { type(smallSize) }

    static func nsFont(_ size: CGFloat = textSize, weight: Font.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: nsWeight(weight))
    }

    private static func nsWeight(_ weight: Font.Weight) -> NSFont.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }

    /// The version the bundle carries. Run outside a bundle, as in a debug build, it is the current one.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.5"
    }

    static var versionText: String {
        "Version \(version)"
    }

    /// Counts the way the sketch writes them: 1.317, 10.000.
    static func count(_ value: Int) -> String {
        countFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private static let countFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        formatter.usesGroupingSeparator = true
        return formatter
    }()
}

/// The app's text styles in the system font, at the sizes macOS gives the matching system styles.
extension Font {
    static var uiCaption2: Font { AppChrome.type(10) }
    static var uiCaption: Font { AppChrome.type(10.5) }
    static var uiFootnote: Font { AppChrome.type(10.5) }
    static var uiSubheadline: Font { AppChrome.type(11) }
    static var uiCallout: Font { AppChrome.type(12) }
    static var uiBody: Font { AppChrome.type(12) }
    static var uiHeadline: Font { AppChrome.type(12, weight: .medium) }
    static var uiTitle3: Font { AppChrome.type(15) }
    static var uiTitle2: Font { AppChrome.type(17) }
    static var uiTitle: Font { AppChrome.type(22) }
    static var uiLargeTitle: Font { AppChrome.type(26) }
}

extension View {
    func chromePanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: AppChrome.panelRadius, style: .continuous)
        return self
            .background(AppChrome.panel, in: shape)
            .overlay(shape.stroke(AppChrome.hairline, lineWidth: 0.5))
            .clipShape(shape)
    }

    /// The system font as the standard face, grey as the tint, dark or light as the theme says.
    func chromeDefaults() -> some View {
        modifier(ChromeDefaults())
    }
}

/// A sheet or popover in the colours of the theme. Opened from the preview it would take the preview's paper and
/// ink along; this puts it back on the panel grey, so it reads the same whatever colours the preview has.
struct ChromeSheet: ViewModifier {
    @ObservedObject private var theme = PaperSettings.shared

    func body(content: Content) -> some View {
        content
            .paperColors(ink: AppChrome.ink, paper: AppChrome.panel)
            .font(AppChrome.type())
            // Under the arrow of a popover too.
            .background { Rectangle().fill(AppChrome.panel).ignoresSafeArea() }
            .background(ThemeWindow(dark: theme.themeDark))
            // Last, so the ground above is dark or light with the theme too, and not with the paper it was
            // opened from: a light ground under light text otherwise.
            .environment(\.colorScheme, theme.themeDark ? .dark : .light)
    }
}

/// Gives the window of a popover or sheet the appearance of the theme. Opened from a paper of the other
/// brightness, the window itself would be light under light text or dark under dark text: its own ground and
/// its system controls go by the window, the labels by the theme.
private struct ThemeWindow: NSViewRepresentable {
    var dark: Bool

    func makeNSView(context: Context) -> Probe {
        let view = Probe()
        view.dark = dark
        return view
    }

    func updateNSView(_ view: Probe, context: Context) {
        view.dark = dark
        view.apply()
    }

    final class Probe: NSView {
        var dark = true

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        func apply() {
            let name: NSAppearance.Name = dark ? .darkAqua : .aqua
            guard let window, window.appearance?.name != name else { return }
            window.appearance = NSAppearance(named: name)
        }
    }
}

private struct ChromeDefaults: ViewModifier {
    @ObservedObject private var theme = PaperSettings.shared

    func body(content: Content) -> some View {
        content
            .font(AppChrome.type())
            .preferredColorScheme(theme.mode.scheme)
            .tint(AppChrome.highlight)
    }
}

/// The small chevron of a part that folds. It points where a click takes the content: down while folded, since
/// the content then opens under the title, and up while open, since it folds back into the title.
struct ChromeChevron: View {
    var open: Bool
    var color: Color?
    var size: CGFloat = 7
    /// Sideways for the sections of the dock: left when open, right when folded.
    var sideways = false
    /// For what comes up from the bottom edge, like the dock: down while open, up while hidden.
    var rises = false
    @Environment(\.surface) private var surface

    private var symbol: String {
        if sideways { return open ? "chevron.left" : "chevron.right" }
        return open != rises ? "chevron.up" : "chevron.down"
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(color ?? surface.ink)
            .frame(width: 10, height: 12)
            .contentShape(Rectangle())
    }
}

/// A grey rounded field behind a row while the pointer is over it, so every clickable row answers.
struct RowHover: ViewModifier {
    var radius: CGFloat = 5
    @State private var hovering = false
    @Environment(\.surface) private var surface

    func body(content: Content) -> some View {
        content
            .background(hovering ? surface.control : Color.clear, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .onHover { hovering = $0 }
    }
}

// MARK: Hover hints

extension View {
    /// The text that says what a control does, shown beside the pointer shortly after it comes to rest there.
    /// It takes the place of SwiftUI's `help` for every plain string in the app, as the system's tooltip takes
    /// well over a second to come.
    func help(_ text: String) -> some View {
        modifier(HoverHint(text: text))
    }
}

private struct HoverHint: ViewModifier {
    var text: String
    @State private var inside = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                inside = hovering
                if hovering {
                    HintPanel.shared.schedule(text)
                } else {
                    HintPanel.shared.cancel(text)
                }
            }
            .onChange(of: text) { old, new in
                // A button that changes what it does while the pointer is on it says the new thing.
                guard inside else { return }
                HintPanel.shared.cancel(old)
                HintPanel.shared.schedule(new)
            }
            .onDisappear {
                if inside { HintPanel.shared.cancel(text) }
            }
            .accessibilityHint(Text(text))
    }
}

/// One small window for all hints. It never takes a click or the keyboard, and goes away with the next click,
/// key, or turn of the wheel.
final class HintPanel {
    static let shared = HintPanel()

    private var panel: NSPanel?
    private let label = NSTextField(wrappingLabelWithString: "")
    private var pending: DispatchWorkItem?
    private var wanted = ""
    private var lastShown = Date.distantPast
    private var monitor: Any?

    private static let delay = 0.6
    private static let maxWidth: CGFloat = 280
    private static let pad = NSSize(width: 8, height: 5)

    func schedule(_ text: String) {
        guard !text.isEmpty else { return }
        pending?.cancel()
        wanted = text
        // Moving from one button to the next keeps the hints coming without the wait.
        let wait = panel?.isVisible == true || Date().timeIntervalSince(lastShown) < 0.4 ? 0.05 : HintPanel.delay
        let work = DispatchWorkItem { [weak self] in self?.show(text) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    func cancel(_ text: String) {
        guard wanted == text else { return }
        hide()
    }

    private func hide() {
        pending?.cancel()
        pending = nil
        wanted = ""
        if panel?.isVisible == true {
            lastShown = Date()
            panel?.orderOut(nil)
        }
    }

    private func show(_ text: String) {
        guard wanted == text, NSApp.isActive, NSEvent.pressedMouseButtons == 0 else { return }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.appearance = NSApp.keyWindow?.effectiveAppearance ?? NSApp.effectiveAppearance
        label.stringValue = text
        label.preferredMaxLayoutWidth = HintPanel.maxWidth
        let fit = label.sizeThatFits(NSSize(width: HintPanel.maxWidth, height: 400))
        let size = NSSize(width: ceil(fit.width) + HintPanel.pad.width * 2, height: ceil(fit.height) + HintPanel.pad.height * 2)
        label.frame = NSRect(x: HintPanel.pad.width, y: HintPanel.pad.height, width: ceil(fit.width), height: ceil(fit.height))
        let mouse = NSEvent.mouseLocation
        var origin = NSPoint(x: mouse.x + 12, y: mouse.y - size.height - 18)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX + 4), screen.maxX - size.width - 4)
            // No room under the pointer: the hint goes above it.
            if origin.y < screen.minY + 4 { origin.y = mouse.y + 18 }
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFront(nil)
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]) { [weak self] event in
                self?.hide()
                return event
            }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        let box = NSVisualEffectView()
        box.material = .toolTip
        box.state = .active
        box.wantsLayer = true
        box.layer?.cornerRadius = 5
        box.layer?.masksToBounds = true
        label.font = AppChrome.nsFont(11)
        label.textColor = .labelColor
        label.isSelectable = false
        box.addSubview(label)
        panel.contentView = box
        return panel
    }
}
