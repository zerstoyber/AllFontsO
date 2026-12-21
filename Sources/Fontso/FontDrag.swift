import AppKit
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

struct FontDragItem: Codable, Transferable, Hashable {
    var identities: [String]
    var listName: String = ""
    var outsideName: String = ""
    var outsideSource: String = ""
    var outsideURL: String = ""
    /// Set when a sidebar row itself is dragged, so rows of the same kind can be rearranged.
    var sidebarKind: String = ""
    var sidebarID: Int64 = 0

    init(
        identities: [String] = [],
        listName: String = "",
        outsideName: String = "",
        outsideSource: String = "",
        outsideURL: String = "",
        sidebarKind: String = "",
        sidebarID: Int64 = 0
    ) {
        self.identities = identities
        self.listName = listName
        self.outsideName = outsideName
        self.outsideSource = outsideSource
        self.outsideURL = outsideURL
        self.sidebarKind = sidebarKind
        self.sidebarID = sidebarID
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        identities = try box.decodeIfPresent([String].self, forKey: .identities) ?? []
        listName = try box.decodeIfPresent(String.self, forKey: .listName) ?? ""
        outsideName = try box.decodeIfPresent(String.self, forKey: .outsideName) ?? ""
        outsideSource = try box.decodeIfPresent(String.self, forKey: .outsideSource) ?? ""
        outsideURL = try box.decodeIfPresent(String.self, forKey: .outsideURL) ?? ""
        sidebarKind = try box.decodeIfPresent(String.self, forKey: .sidebarKind) ?? ""
        sidebarID = try box.decodeIfPresent(Int64.self, forKey: .sidebarID) ?? 0
    }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

/// The drag that is under way inside the app. The rows a drag passes over ask here what is being dragged,
/// instead of reading the pasteboard while the drag still hovers: on recent macOS that read can hold up the
/// main thread, and part of the window stops answering. It also tells the views that a drag is on, so the
/// dragged fonts can step back and the lists can show that they take them.
@Observable
final class FontDragSession {
    static let shared = FontDragSession()

    /// What is dragged, while the mouse button is down. Views read this to show the drag.
    private(set) var dragging: FontDragItem?
    /// The identities of the dragged fonts, for rows that ask whether they are among them.
    private(set) var draggedIdentities: Set<String> = []

    @ObservationIgnored private var item: FontDragItem?
    /// The change count of the drag pasteboard this item was first seen with. Another count is another drag.
    @ObservationIgnored private var change: Int?
    @ObservationIgnored private var watch: Timer?

    /// Called when a drag starts, with what it carries.
    func begin(_ item: FontDragItem) {
        self.item = item
        change = nil
        // The views change on the next turn, so the drag starts from an untouched view.
        DispatchQueue.main.async {
            self.dragging = item
            // A dragged list row moves the row, not its fonts.
            self.draggedIdentities = item.sidebarKind.isEmpty ? Set(item.identities) : []
            self.watch?.invalidate()
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                if NSEvent.pressedMouseButtons & 1 == 0 { self?.finish() }
            }
            // A drag runs the event-tracking mode of the run loop.
            RunLoop.main.add(timer, forMode: .common)
            self.watch = timer
        }
    }

    private func finish() {
        watch?.invalidate()
        watch = nil
        dragging = nil
        draggedIdentities = []
    }

    /// The item of the drag now over a drop target; nil when that drag did not start in this app.
    var current: FontDragItem? {
        guard let item else { return nil }
        let now = NSPasteboard(name: .drag).changeCount
        if let change, change != now {
            self.item = nil
            return nil
        }
        change = now
        return item
    }
}

/// The small card that follows the pointer: what is dragged, and how many.
private struct FontDragBadge: View {
    var title: String
    var count: Int

    var body: some View {
        // The selection can make the drag larger than the row it started on.
        let total = max(count, FontDragSession.shared.current?.identities.count ?? 0)
        HStack(spacing: 6) {
            Image(systemName: "textformat")
                .font(.system(size: 10, weight: .medium))
            Text(title)
                .font(AppChrome.type(12, weight: .medium))
                .lineLimit(1)
            if total > 1 {
                Text("\(total)")
                    .font(AppChrome.type(10, weight: .medium))
                    .monospacedDigit()
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .foregroundStyle(AppChrome.panel)
                    .background(AppChrome.ink, in: Capsule())
            }
        }
        .foregroundStyle(AppChrome.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(AppChrome.panel, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(AppChrome.highlight, lineWidth: 1))
        .frame(maxWidth: 260)
    }
}

extension View {
    /// Makes a view the start of a font drag. The item is worked out when the drag starts, not with every
    /// redraw, and the pointer carries a card with the name and the number of fonts.
    func fontDrag(title: String, count: Int = 1, _ item: @escaping () -> FontDragItem) -> some View {
        onDrag {
            let dragged = item()
            FontDragSession.shared.begin(dragged)
            let provider = NSItemProvider()
            if let data = try? JSONEncoder().encode(dragged) {
                provider.registerDataRepresentation(forTypeIdentifier: UTType.json.identifier, visibility: .ownProcess) { completion in
                    completion(data, nil)
                    return nil
                }
            }
            provider.suggestedName = title
            return provider
        } preview: {
            FontDragBadge(title: title, count: count)
        }
    }
}
