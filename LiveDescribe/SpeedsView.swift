import SwiftUI

struct SpeedsView: View {
    @ObservedObject var speeds: SpeedLog
    @State private var confirming = false

    var body: some View {
        List {
            if speeds.models.isEmpty {
                Text("No models used yet.")
            } else {
                Section {
                    ForEach(speeds.ranked) { speed in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(VisionModel.name(for: speed.id)).font(.headline)
                            ForEach(speed.details, id: \.self) { Text($0) }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(([VisionModel.name(for: speed.id)] + speed.details).joined(separator: ". "))
                    }
                } footer: {
                    Text("Time from taking the picture to the model's full answer. The fastest average is first.")
                        .font(.body)
                        .foregroundStyle(Color.primary)
                }
                Button("Clear the list") { confirming = true }
                    .foregroundStyle(Color.primary)
            }
        }
        .navigationTitle("Model speeds")
        .confirmationDialog("Clear all model speeds?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { speeds.clear() }
        }
    }
}
