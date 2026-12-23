import SwiftUI

struct ContentView: View {
    @ObservedObject var engine: DescriptionEngine
    @ObservedObject var settings: AppSettings
    @ObservedObject var speeds: SpeedLog
    let services: Services

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(engine.status)
                    .font(.title2)
                    .accessibilityIdentifier("status")

                if !engine.lastDescription.isEmpty {
                    ScrollView {
                        Text(engine.lastDescription)
                            .font(.title3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("description")
                    }
                    .frame(maxHeight: 180)
                }

                Button {
                    engine.isRunning ? engine.stop() : engine.start()
                } label: {
                    Text(engine.isRunning ? "Stop" : "Start describing")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.yellow, in: RoundedRectangle(cornerRadius: 24))
                }

                NavigationLink { SpeedsView(speeds: speeds) } label: { row("Model speeds") }
                NavigationLink { SettingsView(settings: settings, services: services) } label: { row("Settings") }
            }
            .padding()
            .navigationTitle("LiveDescribe")
        }
    }

    private func row(_ title: String) -> some View {
        Text(title)
            .font(.title2.bold())
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
