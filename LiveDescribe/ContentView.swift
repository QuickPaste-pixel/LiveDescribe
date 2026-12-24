import SwiftUI

struct ContentView: View {
    @ObservedObject var engine: DescriptionEngine
    @ObservedObject var settings: AppSettings
    @ObservedObject var speeds: SpeedLog
    let services: Services

    var body: some View {
        NavigationStack {
            // The text that changes in length comes last, so the buttons never move.
            ScrollView {
                VStack(spacing: 14) {
                    Button(action: toggle) {
                        Text(engine.isRunning ? "Stop" : "Start describing")
                            .font(.largeTitle.bold())
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 190)
                            .background(.yellow, in: RoundedRectangle(cornerRadius: 24))
                    }
                    .accessibilityAddTraits(.startsMediaSession)

                    Button {
                        engine.activity == .listening ? engine.finishQuestion() : engine.ask(.question)
                    } label: { row(engine.activity == .listening ? "Send the question" : "Ask a question") }
                        // Keeps VoiceOver quiet while the microphone listens.
                        .accessibilityAddTraits(.startsMediaSession)
                    Button { engine.ask(.readText) } label: { row("Read text") }
                        .accessibilityAddTraits(.startsMediaSession)

                    NavigationLink { SpeedsView(speeds: speeds, services: services) } label: { row("Speeds and cost") }
                    NavigationLink { SettingsView(settings: settings, services: services) } label: { row("Settings") }

                    Text(engine.status)
                        .font(.title2)
                        .accessibilityIdentifier("status")
                    if engine.sessionCost > 0 {
                        Text("This session cost \(ModelSpeed.money(engine.sessionCost)).").font(.title3)
                    }
                    if !engine.lastDescription.isEmpty {
                        Text(engine.lastDescription)
                            .font(.title3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("description")
                    }
                }
                .padding()
            }
            .navigationTitle("LiveDescribe")
        }
        // A two-finger double tap starts and stops, wherever VoiceOver is on the screen.
        .accessibilityAction(.magicTap, toggle)
    }

    private func toggle() {
        engine.isRunning ? engine.stop() : engine.start()
    }

    private func row(_ title: String) -> some View {
        Text(title)
            .font(.title2.bold())
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
