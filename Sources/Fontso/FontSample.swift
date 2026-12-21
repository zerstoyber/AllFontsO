import AppKit
import FontsoCore
import SwiftUI

struct FamilySample: View {
    let face: FontFace
    let text: String
    let size: CGFloat
    var expands = false
    @State private var image: CGImage?

    var body: some View {
        Group {
            if expands {
                sampleBody
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                sampleBody
                    .frame(maxWidth: .infinity, minHeight: size * 1.4, maxHeight: size * 1.9, alignment: .leading)
            }
        }
    }

    private var sampleBody: some View {
        Group {
            if let image {
                sampleImage(image)
            } else {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: size * 1.4)
            }
        }
        .task(id: "\(face.identity)|\(drawnText)|\(Int(size))|\(expands)") {
            let path = face.filePath
            let index = face.faceIndex
            let sample = drawnText
            let point = size
            let rendered = await Task.detached(priority: .utility) {
                SampleLineCache.image(path: path, index: index, text: sample, size: point)
            }.value
            if !Task.isCancelled {
                image = rendered
            }
        }
    }

    private var drawnText: String {
        guard !expands else { return text }
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? " " : trimmed
    }

    @ViewBuilder
    private func sampleImage(_ image: CGImage) -> some View {
        let picture = Image(decorative: image, scale: 2)
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(.primary)
        if expands {
            picture
                .aspectRatio(CGFloat(image.width) / CGFloat(max(image.height, 1)), contentMode: .fit)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            picture
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: size * 1.9, alignment: .leading)
        }
    }
}

enum SampleLineCache {
    private final class Box: NSObject {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 2500
        return cache
    }()

    static func image(path: String, index: Int, text: String, size: CGFloat) -> CGImage? {
        let key = "\(path)\n\(index)\n\(text)\n\(Int(size))" as NSString
        if let hit = cache.object(forKey: key) { return hit.image }
        guard let rendered = SpecimenRenderer.line(filePath: path, faceIndex: index, text: text, pointSize: size) else {
            return nil
        }
        cache.setObject(Box(rendered), forKey: key)
        return rendered
    }

    /// Drops every rendered sample line so the next draw opens the files again.
    static func clear() {
        cache.removeAllObjects()
    }
}

/// The sample of a cut that is not being typed in: a picture, drawn off the main thread, that is set exactly like
/// the editable sample. Same size, spacing, line height, and line breaks, so every cut in the preview follows the
/// sliders and nothing moves when a cut is clicked.
struct StaticSample: View {
    let face: FontFace
    let text: String
    var pointSize: Double
    var tracking: Double
    var leading: Double
    var variations: [UInt32: Double] = [:]
    var featureOverrides: [String: Bool] = [:]
    @State private var image: CGImage?
    @State private var width: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: height)
            if let image = shown {
                Image(decorative: image, scale: StaticSampleRenderer.scale)
                    .renderingMode(.template)
                    .interpolation(.high)
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { width = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, value in width = value }
            }
        )
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
        .task(id: request) {
            guard let request else { return }
            let rendered = await Task.detached(priority: .userInitiated) {
                StaticSampleRenderer.image(request)
            }.value
            if !Task.isCancelled {
                image = rendered
                if let rendered {
                    SampleHeights.shared[face.id] = CGFloat(rendered.height) / StaticSampleRenderer.scale
                }
            }
        }
    }

    /// The picture for what is asked for now when it is already drawn, otherwise the last one until the new one is.
    private var shown: CGImage? {
        request.flatMap(StaticSampleRenderer.cached) ?? image
    }

    private var request: StaticSampleRenderer.Request? {
        guard width > 40 else { return nil }
        return StaticSampleRenderer.Request(
            path: face.filePath,
            index: face.faceIndex,
            text: text,
            pointSize: pointSize,
            tracking: tracking,
            leading: leading,
            width: width.rounded(.down),
            variations: variations,
            featureOverrides: featureOverrides
        )
    }

    /// The height of the picture, or a guess from the number of lines until the first one is drawn.
    private var height: CGFloat {
        if let image = shown { return CGFloat(image.height) / StaticSampleRenderer.scale }
        // The height this cut had a moment ago, as a picture or as the editable sample.
        if let known = SampleHeights.shared[face.id] { return known }
        let rows = max(1, text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count)
        return max(44, CGFloat(rows) * CGFloat(pointSize * leading) + InkTextView.inset.height * 2)
    }
}

/// The last height of each cut's sample in the preview. The editable sample and the picture hand over to each
/// other with it, so a click into a cut does not make its card taller or shorter for a moment.
final class SampleHeights {
    static let shared = SampleHeights()
    private var heights: [Int64: CGFloat] = [:]

    subscript(id: Int64) -> CGFloat? {
        get { heights[id] }
        set {
            if heights.count > 20_000 { heights.removeAll(keepingCapacity: true) }
            heights[id] = newValue
        }
    }
}

enum StaticSampleRenderer {
    static let scale: CGFloat = 2

    struct Request: Hashable, Sendable {
        var path: String
        var index: Int
        var text: String
        var pointSize: Double
        var tracking: Double
        var leading: Double
        var width: CGFloat
        var variations: [UInt32: Double]
        var featureOverrides: [String: Bool]

        fileprivate var key: NSString {
            let axes = variations.keys.sorted().map { "\($0):\(variations[$0] ?? 0)" }.joined(separator: ",")
            let features = featureOverrides.keys.sorted().map { "\($0)=\(featureOverrides[$0] ?? false)" }.joined(separator: ",")
            return "\(path)\n\(index)\n\(pointSize)|\(tracking)|\(leading)|\(width)|\(axes)|\(features)\n\(text)" as NSString
        }
    }

    private final class Box: NSObject {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    /// Large samples are large pictures, so the store is held to a number of bytes, not of pictures.
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.totalCostLimit = 256 * 1024 * 1024
        return cache
    }()

    static func clear() {
        cache.removeAllObjects()
    }

    static func cached(_ request: Request) -> CGImage? {
        cache.object(forKey: request.key)?.image
    }

    static func image(_ request: Request) -> CGImage? {
        let key = request.key
        if let hit = cache.object(forKey: key) { return hit.image }
        guard let rendered = draw(request) else { return nil }
        cache.setObject(Box(rendered), forKey: key, cost: rendered.bytesPerRow * rendered.height)
        return rendered
    }

    /// Lays the text out with TextKit as the editable sample does, and draws it in black on a clear canvas as
    /// wide as that sample's text view.
    private static func draw(_ request: Request) -> CGImage? {
        let features = request.featureOverrides.isEmpty
            ? []
            : FontFeatures.settings(FontFeatures.list(filePath: request.path, faceIndex: request.index), overrides: request.featureOverrides)
        guard let font = SpecimenFont.make(
            path: request.path,
            index: request.index,
            size: request.pointSize,
            variations: request.variations,
            features: features
        ) else { return nil }
        let text = request.text.isEmpty ? " " : request.text
        let storage = NSTextStorage(string: text, attributes: [
            .font: font,
            .foregroundColor: NSColor.black,
            .kern: request.tracking,
            .paragraphStyle: SpecimenParagraph.style(lineHeight: CGFloat(request.pointSize * request.leading))
        ])
        let lines = SpecimenLines()
        let reach = SpecimenInk.reach(font: font, text: text)
        lines.top = reach.top
        lines.bottom = reach.bottom
        let layout = OwnGlyphLayoutManager()
        layout.usesFontLeading = false
        layout.delegate = lines
        layout.ownFonts = [font.fontName]
        storage.addLayoutManager(layout)
        let inset = InkTextView.inset
        let container = NSTextContainer(size: NSSize(
            width: max(request.width - inset.width * 2, 20),
            height: CGFloat.greatestFiniteMagnitude
        ))
        container.lineFragmentPadding = InkTextView.sidePadding
        layout.addTextContainer(container)
        return withExtendedLifetime(lines) {
            let height = min(InkTextView.fittedHeight(layout, container, bottom: lines.bottom, inset: inset), 6000)
            let pixelWidth = Int((request.width * scale).rounded(.up))
            let pixelHeight = Int((height * scale).rounded(.up))
            guard pixelWidth > 0, pixelHeight > 0, let context = CGContext(
                data: nil,
                width: pixelWidth,
                height: pixelHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            context.translateBy(x: 0, y: CGFloat(pixelHeight))
            context.scaleBy(x: scale, y: -scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            layout.drawGlyphs(forGlyphRange: layout.glyphRange(for: container), at: CGPoint(x: inset.width, y: inset.height))
            NSGraphicsContext.restoreGraphicsState()
            return context.makeImage()
        }
    }
}
