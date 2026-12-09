import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void
    @State private var page = 0

    private struct Page: Identifiable {
        let id: Int
        let icon: String
        let color: Color
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    private let pages = [
        Page(id: 0, icon: "moon.stars.fill", color: Theme.moon, title: "Welcome to Sonniher",
             text: "Sonniher listens while you sleep and saves a short clip whenever it hears snoring, sleep talking, coughing or other sounds. In the morning you'll see when each sound happened, how often, and you can play it back."),
        Page(id: 1, icon: "lock.shield.fill", color: .green, title: "Private by design",
             text: "Sounds are recognized on your iPhone with Apple's built-in sound analysis. Nothing is uploaded. Only short clips around each sound are kept, never the whole night."),
        Page(id: 2, icon: "iphone.radiowaves.left.and.right", color: Theme.accent, title: "Set up for the night",
             text: "Plug in your phone and put it on the nightstand, within an arm's length of your head, with the bottom edge (the microphone) facing you. Tap Start, then lock the phone. Hold the stop button when you wake up."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                ForEach(pages) { item in
                    VStack(spacing: 20) {
                        Spacer()
                        Image(systemName: item.icon)
                            .font(.system(size: 72))
                            .foregroundStyle(item.color)
                        Text(item.title)
                            .font(.title.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(item.text)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Spacer()
                    }
                    .tag(item.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    Task {
                        _ = await NightRecorder.requestPermission()
                        onFinish()
                    }
                }
            } label: {
                (page < pages.count - 1 ? Text("Next") : Text("Allow microphone"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .padding(.horizontal, 24)
            .accessibilityIdentifier("onboarding-next")

            Button("Not now", action: onFinish)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.bottom, 16)
                .accessibilityIdentifier("onboarding-skip")
        }
        .screenBackground()
        .preferredColorScheme(.dark)
    }
}
