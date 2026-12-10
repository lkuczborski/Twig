import AppKit
import SwiftUI
import TwigCore

/// Each agent's icon, bundled in `Resources/SourceIcons` so a tool looks the same on every Mac,
/// whether or not its app is installed. A build run without the app bundle falls back to a monogram.
@MainActor
final class WorktreeSourceIcons {
    private var cache: [WorktreeSource: NSImage?] = [:]

    func icon(for source: WorktreeSource) -> NSImage? {
        if let cached = cache[source] { return cached }
        let icon = Bundle.main.url(forResource: source.rawValue, withExtension: "png", subdirectory: "SourceIcons")
            .flatMap(NSImage.init(contentsOf:))
        cache[source] = icon
        return icon
    }
}

/// The source's bundled icon, shown in one macOS app-icon shape so every agent matches.
///
/// The files in `Resources/SourceIcons` stay exactly as each vendor published them;
/// the shape is applied here. Following Apple's icon grid, the artwork fills the
/// central 824/1024 of the frame with continuous corners of 22.5% of that square.
struct WorktreeSourceIcon: View {
    let source: WorktreeSource
    let image: NSImage?
    var size: CGFloat = 16

    /// How each published asset maps onto the shared shape.
    enum Artwork {
        /// A finished macOS app icon that already includes the grid's padding and shape.
        case appIcon
        /// A square or rounded-square tile, drawn into the grid and given the shared corners.
        case tile
        /// A mark on a transparent background, drawn as published within the same square, without a tile.
        case mark
    }

    static func artwork(for source: WorktreeSource) -> Artwork {
        switch source {
        case .codex: .appIcon
        case .antigravity: .mark
        default: .tile
        }
    }

    var body: some View {
        let content = size * 824 / 1024
        let shape = RoundedRectangle(cornerRadius: content * 0.225, style: .continuous)
        Group {
            if let image {
                switch Self.artwork(for: source) {
                case .appIcon:
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                case .tile:
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                        .frame(width: content, height: content).clipShape(shape)
                case .mark:
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                        .frame(width: content, height: content)
                }
            } else {
                shape.fill(Color.secondary.opacity(0.22))
                    .overlay {
                        Text(monogram).font(.system(size: content * 0.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.75)).minimumScaleFactor(0.5)
                    }
                    .frame(width: content, height: content)
            }
        }
        .frame(width: size, height: size)
        .help("From \(source.displayName)")
        .accessibilityLabel("From \(source.displayName)")
    }

    private var monogram: String {
        switch source {
        case .codex: "Cx"
        case .claudeCode: "CC"
        case .grokBuild: "GB"
        case .devin: "D"
        case .antigravity: "AG"
        case .conductor: "Co"
        case .t3Code: "T3"
        case .openCode: "OC"
        case .repository, .git: ""
        }
    }
}
