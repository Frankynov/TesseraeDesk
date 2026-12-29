import SwiftUI
import UIKit

// MARK: - E-Ink Studio Palette (iPadOS UIKit-backed dynamic colors)

public enum StudioPalette {
    public static var paperBackground: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.098, green: 0.094, blue: 0.086, alpha: 1.0)
                : UIColor(red: 0.961, green: 0.961, blue: 0.969, alpha: 1.0) // #F5F5F7
        })
    }

    public static var cardSurface: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.145, green: 0.140, blue: 0.128, alpha: 1.0)
                : UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0) // #FFFFFF
        })
    }

    public static var elevatedSurface: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.185, green: 0.178, blue: 0.165, alpha: 1.0)
                : UIColor(red: 0.937, green: 0.937, blue: 0.949, alpha: 1.0) // #EFEFF2
        })
    }

    public static var bezelColor: Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.24, green: 0.23, blue: 0.21, alpha: 1.0)
                : UIColor(red: 0.149, green: 0.153, blue: 0.169, alpha: 1.0) // #26272B
        })
    }

    public static var hairline: Color {
        Color.primary.opacity(0.09)
    }

    public static let inkLive = Color(red: 0.12, green: 0.52, blue: 0.34)
    public static let inkCycle = Color(red: 0.19, green: 0.39, blue: 0.78)
    public static let inkInterval = Color(red: 0.78, green: 0.48, blue: 0.06)
    public static let inkDaily = Color(red: 0.50, green: 0.26, blue: 0.68)
    public static let inkManual = Color(red: 0.07, green: 0.52, blue: 0.55)
    public static let inkPending = Color(red: 0.86, green: 0.44, blue: 0.08)
    public static let inkError = Color(red: 0.78, green: 0.21, blue: 0.21)
    public static let inkPaused = Color(red: 0.44, green: 0.45, blue: 0.47)

    public static let stepSlicePalette: [Color] = [
        Color(red: 0.22, green: 0.45, blue: 0.84),
        Color(red: 0.14, green: 0.56, blue: 0.42),
        Color(red: 0.78, green: 0.50, blue: 0.10),
        Color(red: 0.54, green: 0.30, blue: 0.70),
        Color(red: 0.10, green: 0.56, blue: 0.62)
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
        case "daily": "clock.badge.checkmark"
        case "interval": "repeat"
        case "manual": "hand.tap"
        default: "arrow.trianglehead.2.clockwise.rotate.90"
        }
    }
}

public enum StudioMotion {
    public static let snappy = Animation.spring(response: 0.26, dampingFraction: 0.82)
    public static let gentle = Animation.spring(response: 0.38, dampingFraction: 0.86)
}

// MARK: - View Modifiers

public extension View {
    func studioCard(
        cornerRadius: CGFloat = 16,
        tint: Color? = nil,
        isHighlighted: Bool = false,
        isPending: Bool = false
    ) -> some View {
        let strokeColor: Color = isPending
            ? StudioPalette.inkPending.opacity(0.62)
            : (isHighlighted ? (tint ?? .accentColor).opacity(0.55) : StudioPalette.hairline)

        return self
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(StudioPalette.cardSurface)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(tint.opacity(0.055))
                        }
                    }
                    .shadow(color: .black.opacity(0.04), radius: 3, x: 0, y: 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: isPending || isHighlighted ? 1.5 : 0.9)
            }
    }

    func inkBadge(color: Color, filled: Bool = false) -> some View {
        self
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(filled ? color : color.opacity(0.14))
            )
            .foregroundStyle(filled ? Color.white : color)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(color.opacity(filled ? 0 : 0.22), lineWidth: 0.6)
            )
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
        case "spectra_6": [.black, .white, .yellow, .red, .blue, .green]
        case "bwry_4": [.black, .white, .red, .yellow]
        case "bwr_3": [.black, .white, .red]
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
        HStack(spacing: 3.5) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.28), lineWidth: 0.6))
            }
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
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
        case .added: Text("NEW").inkBadge(color: StudioPalette.inkLive, filled: true)
        case .modified: Text("STAGED").inkBadge(color: StudioPalette.inkPending, filled: true)
        case .deleted: Text("DELETE").inkBadge(color: StudioPalette.inkError, filled: true)
        }
    }
}

// MARK: - Lightweight FlowLayout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 600
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x + sz.width > maxW && x > 0 {
                x = 0
                y += lineH + spacing
                lineH = 0
            }
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
        return CGSize(width: maxW, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += lineH + spacing
                lineH = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
    }
}

// MARK: - Reusable Touch-Friendly Timeline Bar

public struct PadTimelineBarView: View {
    public let segments: [TimelineSegment]
    public let pauses: [PauseSegment]
    public let nowMinute: Int?
    public let showHourLabels: Bool
    public let rowHeight: CGFloat
    public let onTapSegment: ((String) -> Void)?

    public init(
        segments: [TimelineSegment],
        pauses: [PauseSegment] = [],
        nowMinute: Int? = nil,
        showHourLabels: Bool = false,
        rowHeight: CGFloat = 30,
        onTapSegment: ((String) -> Void)? = nil
    ) {
        self.segments = segments
        self.pauses = pauses
        self.nowMinute = nowMinute
        self.showHourLabels = showHourLabels
        self.rowHeight = rowHeight
        self.onTapSegment = onTapSegment
    }

    public var body: some View {
        VStack(spacing: 4) {
            if showHourLabels {
                HStack {
                    ForEach([0, 4, 8, 12, 16, 20, 24], id: \.self) { hour in
                        Text(String(format: "%02d", hour))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                        if hour < 24 { Spacer(minLength: 0) }
                    }
                }
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let height = geo.size.height

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(StudioPalette.elevatedSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(StudioPalette.hairline, lineWidth: 0.7)
                        )

                    Canvas { ctx, size in
                        let w = size.width
                        let h = size.height
                        for hour in [4, 8, 12, 16, 20] {
                            let gx = w * CGFloat(hour) / 24.0
                            let alpha: Double = hour == 12 ? 0.12 : 0.055
                            ctx.fill(Path(CGRect(x: gx, y: 2, width: 1, height: h - 4)), with: .color(Color.primary.opacity(alpha)))
                        }
                    }

                    ForEach(segments) { seg in
                        let startFrac = max(0, min(1, seg.startMin / 1440.0))
                        let rawSpan = max(0.008, (seg.endMin - seg.startMin) / 1440.0)
                        let segW = max(seg.kind == "daily" ? 8 : 12, min(width - width * CGFloat(startFrac), width * CGFloat(rawSpan)))
                        let color = StudioPalette.colorForKind(seg.kind)

                        Button {
                            onTapSegment?(seg.lineupId)
                        } label: {
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(color.opacity(seg.live ? 0.88 : 0.65))
                                if segW > 56 {
                                    Text(seg.label.isEmpty ? seg.lineupName : seg.label)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .padding(.horizontal, 6)
                                }
                            }
                            .frame(width: segW, height: height - 6)
                        }
                        .buttonStyle(.plain)
                        .offset(x: width * CGFloat(startFrac))
                    }

                    // Quiet hours mask drawn ON TOP of segments so held hours clearly read as asleep
                    ForEach(pauses) { pause in
                        let startFrac = max(0, min(1, pause.startMin / 1440.0))
                        let endFrac = max(startFrac, min(1, pause.endMin / 1440.0))
                        let segW = max(3, width * CGFloat(endFrac - startFrac))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(StudioPalette.elevatedSurface.opacity(0.92))
                            .overlay(
                                Canvas { ctx, size in
                                    var x: CGFloat = -size.height
                                    while x < size.width + size.height {
                                        var p = Path()
                                        p.move(to: CGPoint(x: x, y: size.height))
                                        p.addLine(to: CGPoint(x: x + size.height, y: 0))
                                        ctx.stroke(p, with: .color(Color.primary.opacity(0.10)), lineWidth: 1)
                                        x += 7
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.7)
                            )
                            .overlay {
                                if segW > 42 && height >= 22 {
                                    Text("Sleep")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: segW, height: height - 4)
                            .offset(x: width * CGFloat(startFrac))
                            .allowsHitTesting(false)
                    }

                    if let nowMinute {
                        let frac = max(0, min(1, Double(nowMinute) / 1440.0))
                        Rectangle()
                            .fill(StudioPalette.inkError)
                            .frame(width: 2, height: height + 2)
                            .overlay(alignment: .top) {
                                Circle().fill(StudioPalette.inkError).frame(width: 6, height: 6).offset(y: -3)
                            }
                            .offset(x: width * CGFloat(frac) - 1)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(height: rowHeight)
        }
    }
}
