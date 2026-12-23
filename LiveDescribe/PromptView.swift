import SwiftUI

/// The instructions given to the model with every picture.
struct PromptView: View {
    @ObservedObject var settings: AppSettings
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Saved as you type, and used from the next picture.")
            TextEditor(text: $settings.prompt)
                .font(.body)
                .accessibilityLabel("Prompt text")
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            Button { confirming = true } label: {
                Text("Restore the original prompt")
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding()
        .navigationTitle("Prompt")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Replace your prompt with the original?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Restore", role: .destructive) {
                settings.prompt = OpenRouter.originalPrompt
                AccessibilityNotification.Announcement("Original prompt restored.").post()
            }
        }
    }
}
