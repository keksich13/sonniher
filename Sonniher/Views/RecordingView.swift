import SwiftUI

/// The dark screen shown all night while listening.
struct RecordingView: View {
    @EnvironmentObject private var recorder: NightRecorder
    @EnvironmentObject private var meter: LiveMeter
    @State private var dimmed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                statusPill
                    .padding(.top, 24)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(spacing: 6) {
                        Text(context.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 76, weight: .thin, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        if let night = recorder.session {
                            Text("Listening for \(Format.duration(context.date.timeIntervalSince(night.start)))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                LevelMeterView(level: meter.level, hearing: meter.hearing)
                    .padding(.horizontal, 32)

                countsRow

                if let last = recorder.lastEvent {
                    HStack(spacing: 8) {
                        CategoryIcon(category: last.category, size: 24)
                        Text("Last: \(last.category.title) at \(Format.clock(last.start))", comment: "Last sound heard, for example: Last: Snoring at 2:13 AM")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                HoldToStopButton {
                    recorder.stop()
                }
                .accessibilityIdentifier("stop-button")

                HStack(spacing: 20) {
                    Button {
                        withAnimation { dimmed = true }
                    } label: {
                        Label("Dim screen", systemImage: "moon.fill")
                            .font(.footnote)
                    }
                    .buttonStyle(.bordered)
                    .tint(.gray)
                }

                Text("You can lock your phone. Sonniher keeps listening.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 12)
            }
            .padding(.horizontal)

            if dimmed {
                Color.black
                    .opacity(0.94)
                    .ignoresSafeArea()
                    .overlay(
                        Text("Tap to wake")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.15))
                    )
                    .onTapGesture { withAnimation { dimmed = false } }
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(dimmed)
        .persistentSystemOverlays(dimmed ? .hidden : .automatic)
    }

    @ViewBuilder
    private var statusPill: some View {
        switch recorder.status {
        case .waiting(let until):
            pill(text: "Detection starts at \(Format.clock(until))", color: Theme.moon, icon: "timer")
        case .listening:
            pill(text: meter.hearing ? "Hearing something…" : "Listening", color: meter.hearing ? .pink : .green, icon: "waveform")
        case .interrupted:
            pill(text: "Paused by another app. Open Sonniher to resume.", color: .orange, icon: "pause.circle.fill")
        case .idle:
            pill(text: "Finishing…", color: .gray, icon: "hourglass")
        }
    }

    private func pill(text: LocalizedStringKey, color: Color, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(color.opacity(0.15)))
            .multilineTextAlignment(.center)
    }

    private var countsRow: some View {
        HStack(spacing: 0) {
            ForEach(SoundCategory.allCases) { category in
                VStack(spacing: 6) {
                    CategoryIcon(category: category, size: 34)
                    Text(recorder.session?.count(of: category) ?? 0, format: .number)
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(category.shortTitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(category.title): \(recorder.session?.count(of: category) ?? 0)"))
            }
        }
    }
}
