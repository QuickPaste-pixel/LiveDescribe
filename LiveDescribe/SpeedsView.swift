import SwiftUI

struct SpeedsView: View {
    @ObservedObject var speeds: SpeedLog
    let services: Services
    @State private var confirming = false
    @State private var spent = ""

    var body: some View {
        List {
            Section {
                Button("Check what my key has spent") { Task { await checkSpending() } }
                    .foregroundStyle(Color.primary)
                if !spent.isEmpty { Text(spent) }
            }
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
                    Text("Time from taking the picture to the model's full answer. The fastest average is first. Costs are what OpenRouter reported for finished answers, so answers cut off by a turn or by Stop are missing.")
                        .font(.body)
                        .foregroundStyle(Color.primary)
                }
                Button("Clear the list") { confirming = true }
                    .foregroundStyle(Color.primary)
            }
        }
        .navigationTitle("Speeds and cost")
        .confirmationDialog("Clear all speeds and costs?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { speeds.clear() }
        }
    }

    private func checkSpending() async {
        do {
            let spending = try await services.spending()
            spent = "This key has spent \(ModelSpeed.money(spending.today)) today "
                + "and \(ModelSpeed.money(spending.month)) this month."
        } catch let error as DescribeError {
            spent = error.localizedDescription
        } catch {
            spent = "OpenRouter could not be reached."
        }
        AccessibilityNotification.Announcement(spent).post()
    }
}
