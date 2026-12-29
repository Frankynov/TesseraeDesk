import SwiftUI
import TesseraeCore

public struct TimelineBarView: View {
    public let segments: [TimelineSegment]
    public let pauses: [PauseSegment]
    public let nowMinute: Int?
    public let showHourLabels: Bool
    public let rowHeight: CGFloat
    public let onTapSegment: ((String) -> Void)?

    @State private var hoveredSegmentId: String?

    public init(
        segments: [TimelineSegment],
        pauses: [PauseSegment] = [],
        nowMinute: Int? = nil,
        showHourLabels: Bool = false,
        rowHeight: CGFloat = 28,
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
                    ForEach([0, 3, 6, 9, 12, 15, 18, 21, 24], id: \.self) { hour in
                        Text(String(format: "%02d", hour))
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.secondary)
                        if hour < 24 { Spacer(minLength: 0) }
                    }
                }
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let height = geo.size.height

                ZStack(alignment: .leading) {
                    // Base paper track
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(StudioPalette.elevatedSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(StudioPalette.hairline, lineWidth: 0.7)
                        )

                    // Vertical grid ticks every 3 hours
                    ForEach([3, 6, 9, 12, 15, 18, 21], id: \.self) { hour in
                        Rectangle()
                            .fill(Color.primary.opacity(hour == 12 ? 0.12 : 0.055))
                            .frame(width: 1, height: height - 4)
                            .offset(x: width * CGFloat(hour) / 24.0)
                    }

                    // Lineup schedule segments
                    ForEach(segments) { seg in
                        let startFrac = max(0, min(1, seg.startMin / 1440.0))
                        let rawSpan = max(0.006, (seg.endMin - seg.startMin) / 1440.0)
                        let segW = max(seg.kind == "daily" ? 6 : 10, min(width - width * CGFloat(startFrac), width * CGFloat(rawSpan)))
                        let color = StudioPalette.colorForKind(seg.kind)
                        let isHovered = hoveredSegmentId == seg.id

                        Button {
                            onTapSegment?(seg.lineupId)
                        } label: {
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(color.opacity(seg.live ? 0.88 : (isHovered ? 0.80 : 0.65)))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .strokeBorder(color.opacity(isHovered ? 0.95 : 0.35), lineWidth: isHovered ? 1.2 : 0.6)
                                    )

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
                        .onHover { hovering in
                            withAnimation(.easeOut(duration: 0.12)) {
                                hoveredSegmentId = hovering ? seg.id : nil
                            }
                        }
                        .help(seg.title.isEmpty ? "\(seg.lineupName) (\(TimelineMath.formatHHMM(Int(seg.startMin)))–\(TimelineMath.formatHHMM(Int(seg.endMin), asEnd: true)))" : seg.title)
                    }

                    // Quiet hours / pause mask drawn ON TOP of schedule segments so held hours clearly read as asleep
                    ForEach(pauses) { pause in
                        let startFrac = max(0, min(1, pause.startMin / 1440.0))
                        let endFrac = max(startFrac, min(1, pause.endMin / 1440.0))
                        let segW = max(3, width * CGFloat(endFrac - startFrac))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(StudioPalette.elevatedSurface.opacity(0.92))
                            .overlay(
                                Canvas { ctx, size in
                                    let step: CGFloat = 7
                                    var x: CGFloat = -size.height
                                    while x < size.width + size.height {
                                        var p = Path()
                                        p.move(to: CGPoint(x: x, y: size.height))
                                        p.addLine(to: CGPoint(x: x + size.height, y: 0))
                                        ctx.stroke(p, with: .color(Color.primary.opacity(0.10)), lineWidth: 1)
                                        x += step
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
                            .help("Quiet hours: \(pause.label) (pushes held)")
                    }

                    // Live playhead indicator
                    if let nowMinute {
                        let frac = max(0, min(1, Double(nowMinute) / 1440.0))
                        Rectangle()
                            .fill(StudioPalette.inkError)
                            .frame(width: 2, height: height + 2)
                            .overlay(alignment: .top) {
                                Circle()
                                    .fill(StudioPalette.inkError)
                                    .frame(width: 6, height: 6)
                                    .offset(y: -3)
                            }
                            .offset(x: width * CGFloat(frac) - 1)
                    }
                }
            }
            .frame(height: rowHeight)
        }
    }
}
