import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let services: Services
    @State private var key = ""
    @State private var keyStatus = ""
    @State private var customModel = ""

    /// The presets, plus the model in use when it was typed in.
    private var choices: [VisionModel] {
        let current = VisionModel(id: settings.model, name: settings.model)
        return VisionModel.presets.contains { $0.id == current.id } ? VisionModel.presets : VisionModel.presets + [current]
    }

    var body: some View {
        Form {
            Section {
                NavigationLink("Prompt") { PromptView(settings: settings) }
                NavigationLink("Voice and speed") { VoiceView(settings: settings, services: services) }
            }
            Section {
                Picker("Start again after", selection: $settings.turnAngle) {
                    Text("Small turns, 20 degrees").tag(20.0)
                    Text("Normal turns, 30 degrees").tag(30.0)
                    Text("Large turns, 45 degrees").tag(45.0)
                    Text("Never").tag(0.0)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: { header("Describe the new view after") }
            Section {
                Toggle("Save credit when nothing moves", isOn: $settings.saveWhenStill)
            }
            Section {
                Text(keyStatus).accessibilityIdentifier("keyStatus")
                SecureField("OpenRouter key", text: $key)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("Save and check key") { Task { await saveKey() } }
                    .foregroundStyle(Color.primary)
            } header: { header("OpenRouter key") }
            Section {
                Picker("Model", selection: $settings.model) {
                    ForEach(choices) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: { header("Model") }
            Section {
                TextField("OpenRouter model ID", text: $customModel)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("Use this model") {
                    let id = customModel.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !id.isEmpty else { return }
                    settings.model = id
                    customModel = ""
                    announce("Now using \(VisionModel.name(for: id)).")
                }
                .foregroundStyle(Color.primary)
            } header: { header("Another model") }
        }
        .navigationTitle("Settings")
        .onAppear { keyStatus = services.keys.read() == nil ? "No key saved." : "A key is saved." }
    }

    /// The standard header text does not grow with the largest text sizes.
    private func header(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(Color.primary).textCase(nil)
    }

    private func saveKey() async {
        let new = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !new.isEmpty {
            guard services.keys.save(new) else {
                show("The iPhone could not save the key.")
                return
            }
            key = ""
        }
        do {
            _ = try await services.spending()
            show("The key works and is saved.")
        } catch let error as DescribeError {
            show(error.localizedDescription)
        } catch {
            show("The key is saved, but OpenRouter could not be reached to check it.")
        }
    }

    private func show(_ text: String) {
        keyStatus = text
        announce(text)
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}
