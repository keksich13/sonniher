import SwiftUI

struct CategoryIcon: View {
    let category: SoundCategory
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: category.systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(category.color)
            .frame(width: size, height: size)
            .background(Circle().fill(category.color.opacity(0.18)))
            .accessibilityHidden(true)
    }
}

struct ScoreRing: View {
    let score: Int
    var size: CGFloat = 96
    var showsLabel = true

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.1), lineWidth: size * 0.1)
            Circle()
                .trim(from: 0, to: CGFloat(max(score, 1)) / 100)
                .stroke(
                    AngularGradient(colors: [SoundCategory.snoring.color, Color.pink, SoundCategory.snoring.color], center: .center),
                    style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(score, format: .number)
                    .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                if showsLabel {
                    Text("score", comment: "Small label under the Snore Score number")
                        .font(.system(size: size * 0.12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Snore score \(score) out of 100")
    }
}

/// Wraps chips onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct FactorChip: View {
    let factor: SleepFactor
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(factor.title, systemImage: factor.systemImage)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? Theme.accent.opacity(0.3) : Color.white.opacity(0.08)))
                .overlay(Capsule().stroke(selected ? Theme.accent : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("factor-\(factor.id)")
    }
}

/// Lets people tag a night with factors and remedies.
struct FactorPicker: View {
    @Binding var selection: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            group(title: "Factors", kind: .factor)
            group(title: "Remedies", kind: .remedy)
        }
    }

    private func group(title: LocalizedStringKey, kind: SleepFactor.Kind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            FlowLayout {
                ForEach(SleepFactor.all.filter { $0.kind == kind }) { factor in
                    FactorChip(factor: factor, selected: selection.contains(factor.id)) {
                        if selection.contains(factor.id) {
                            selection.remove(factor.id)
                        } else {
                            selection.insert(factor.id)
                        }
                    }
                }
            }
        }
    }
}

/// One night in a list: score, date, duration and how many of each sound.
struct NightSummaryRow: View {
    let session: SleepSession

    var body: some View {
        HStack(spacing: 14) {
            ScoreRing(score: session.snoreScore, size: 48, showsLabel: false)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(Format.nightTitle(session))
                        .font(.headline)
                    if session.isActive {
                        Text("Recording")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.red.opacity(0.7)))
                    } else if session.interrupted {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Ended unexpectedly")
                    }
                }
                Text(verbatim: "\(Format.timeRange(session)) · \(Format.duration(session.duration))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    ForEach(SoundCategory.allCases) { category in
                        let count = session.count(of: category)
                        if count > 0 {
                            HStack(spacing: 3) {
                                Image(systemName: category.systemImage)
                                Text(count, format: .number)
                                    .monospacedDigit()
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(category.color)
                            .fixedSize()
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: "\(category.title): \(count)"))
                        }
                    }
                    if session.events.isEmpty && !session.isActive {
                        Text("No sounds detected")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

/// Fills a ring while pressed; acts after a full second so a sleepy tap can't end the night.
struct HoldToStopButton: View {
    let action: () -> Void
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: 6)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 4) {
                Image(systemName: "stop.fill")
                    .font(.title2)
                Text("Hold to stop")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 10)
            }
            .foregroundStyle(.white.opacity(0.85))
        }
        .frame(width: 112, height: 112)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: 1.0, maximumDistance: 50) {
            action()
        } onPressingChanged: { pressing in
            withAnimation(pressing ? .linear(duration: 1.0) : .easeOut(duration: 0.2)) {
                progress = pressing ? 1 : 0
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stop tracking")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

/// A live bar showing how loud the room is above its usual background.
struct LevelMeterView: View {
    let level: Float
    let hearing: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(hearing ? AnyShapeStyle(Color.pink.gradient) : AnyShapeStyle(Theme.accent.opacity(0.6).gradient))
                    .frame(width: max(8, proxy.size.width * CGFloat(min(level, 40) / 40)))
                    .animation(.easeOut(duration: 0.25), value: level)
            }
        }
        .frame(height: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hearing ? Text("Hearing a sound") : Text("Quiet", comment: "Nothing heard right now"))
    }
}
