import SwiftUI
import AppKit
import TesseraeCore

// MARK: - Studio Palette (Neutral macOS-native surfaces + restrained semantic accents)

public enum StudioPalette {
    // Adaptive neutral canvas tones matching macOS Light & Dark appearances
    public static var paperBackground: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.110, green: 0.110, blue: 0.118, alpha: 1.0) // #1C1C1E
                : NSColor(red: 0.961, green: 0.961, blue: 0.969, alpha: 1.0) // #F5F5F7
        })
    }

    public static var cardSurface: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.145, green: 0.145, blue: 0.157, alpha: 1.0) // #252528
                : NSColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0) // #FFFFFF
        })
    }

    public static var elevatedSurface: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.176, green: 0.176, blue: 0.192, alpha: 1.0) // #2D2D31
                : NSColor(red: 0.937, green: 0.937, blue: 0.949, alpha: 1.0) // #EFEFF2
        })
    }

    public static var bezelColor: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.220, green: 0.220, blue: 0.235, alpha: 1.0)
                : NSColor(red: 0.149, green: 0.153, blue: 0.169, alpha: 1.0) // #26272B
        })
    }

    public static var hairline: Color {
        Color.primary.opacity(0.085)
    }

    // Semantic Status Accents (calibrated to sit calmly beside macOS chrome)
    public static let inkLive = Color(red: 0.15, green: 0.56, blue: 0.34)
    public static let inkCycle = Color(red: 0.16, green: 0.44, blue: 0.80)
    public static let inkInterval = Color(red: 0.78, green: 0.48, blue: 0.06)
    public static let inkDaily = Color(red: 0.49, green: 0.33, blue: 0.72)
    public static let inkManual = Color(red: 0.08, green: 0.53, blue: 0.58)
    public static let inkPending = Color(red: 0.85, green: 0.43, blue: 0.07)
    public static let inkError = Color(red: 0.80, green: 0.22, blue: 0.22)
    public static let inkPaused = Color(red: 0.44, green: 0.45, blue: 0.47)

    // Muted, harmonious palette strictly for schedule cadence bars (Proposal A)
    public static let stepSlicePalette: [Color] = [
        Color(red: 0.22, green: 0.47, blue: 0.80),
        Color(red: 0.18, green: 0.56, blue: 0.44),
        Color(red: 0.74, green: 0.50, blue: 0.16),
        Color(red: 0.52, green: 0.36, blue: 0.72),
        Color(red: 0.14, green: 0.54, blue: 0.60)
    ]

    public static func stepColor(index: Int, kind: String) -> Color {
        if kind.lowercased() == "interval" { return inkInterval }
        if kind.lowercased() == "daily" { return inkDaily }
        return stepSlicePalette[abs(index) % stepSlicePalette.count]
    }

    public static func colorForKind(_ kind: String) -> Color {
        switch kind.lowercased() {
        case "daily": inkDaily
        case "interval": inkInterval
        case "manual": inkManual
        default: inkCycle
        }
    }

    public static func colorForStatus(_ status: String) -> Color {
        switch status.lowercased() {
        case "live", "online", "sent", "ok", "connected": inkLive
        case "queued", "waiting", "later", "later_today", "stale": inkInterval
        case "sleeping", "idle": inkCycle
        case "error", "failed", "offline": inkError
        default: inkPaused
        }
    }

    public static func iconForKind(_ kind: String) -> String {
        switch kind.lowercased() {
        case "daily": "clock"
        case "interval": "repeat"
        case "manual": "hand.tap"
        default: "arrow.2.squarepath"
        }
    }
}

public enum StudioMotion {
    public static let snappy = Animation.spring(response: 0.24, dampingFraction: 0.86)
    public static let gentle = Animation.spring(response: 0.34, dampingFraction: 0.88)
}

// MARK: - View Modifiers

public extension View {
    func studioCard(
        cornerRadius: CGFloat = 10,
        tint: Color? = nil,
        isHighlighted: Bool = false,
        isPending: Bool = false
    ) -> some View {
        let clampedRadius = min(cornerRadius, 12)
        let strokeColor: Color = isPending
            ? StudioPalette.inkPending.opacity(0.55)
            : (isHighlighted ? (tint ?? .accentColor).opacity(0.45) : StudioPalette.hairline)

        return self
            .background {
                RoundedRectangle(cornerRadius: clampedRadius, style: .continuous)
                    .fill(StudioPalette.cardSurface)
                    .overlay {
                        if let tint, isHighlighted || isPending {
                            RoundedRectangle(cornerRadius: clampedRadius, style: .continuous)
                                .fill(tint.opacity(0.035))
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: clampedRadius, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: isPending || isHighlighted ? 1.0 : 0.75)
            }
    }

    func inkBadge(color: Color, filled: Bool = false) -> some View {
        self
            .font(.system(size: 10.5, weight: .medium))
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(filled ? color : color.opacity(0.11))
            )
            .foregroundStyle(filled ? Color.white : color)
    }

    func neutralTag() -> some View {
        self
            .font(.system(size: 10.5, weight: .medium))
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(StudioPalette.elevatedSurface)
            )
            .foregroundStyle(.secondary)
    }
}

// MARK: - Gamut Swatch Dots

public struct GamutSwatchView: View {
    public let gamut: String
    public let greyLevels: Int

    public init(gamut: String, greyLevels: Int = 0) {
        self.gamut = gamut
        self.greyLevels = greyLevels
    }

    private var colors: [Color] {
        switch gamut.lowercased() {
        case "spectra_6":
            [.black, .white, .yellow, .red, .blue, .green]
        case "bwry_4":
            [.black, .white, .red, .yellow]
        case "bwr_3":
            [.black, .white, .red]
        default:
            greyLevels >= 16
                ? [.black, Color(white: 0.35), Color(white: 0.7), .white]
                : [.black, Color(white: 0.45), .white]
        }
    }

    public var label: String {
        switch gamut.lowercased() {
        case "spectra_6": "Spectra 6"
        case "bwry_4": "BWRY 4"
        case "bwr_3": "BWR 3"
        case "gray_16": "16-Gray"
        case "gray_4": "4-Gray"
        default: greyLevels > 0 ? "\(greyLevels)-Gray" : gamut
        }
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                Circle()
                    .fill(color)
                    .frame(width: 6.5, height: 6.5)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.24), lineWidth: 0.5))
            }
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)
        }
    }
}

// MARK: - Change Badge

public struct StagedBadgeView: View {
    public let kind: ChangeKind

    public init(kind: ChangeKind) {
        self.kind = kind
    }

    public var body: some View {
        switch kind {
        case .added:
            Text("New").inkBadge(color: StudioPalette.inkLive, filled: true)
        case .modified:
            Text("Staged").inkBadge(color: StudioPalette.inkPending, filled: true)
        case .deleted:
            Text("Delete").inkBadge(color: StudioPalette.inkError, filled: true)
        }
    }
}
