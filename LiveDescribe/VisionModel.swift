import Foundation

struct VisionModel: Identifiable, Hashable {
    let id: String
    let name: String

    static let presets = [
        VisionModel(id: "google/gemini-3.5-flash-lite", name: "Gemini 3.5 Flash Lite"),
        VisionModel(id: "google/gemini-3.1-flash-lite", name: "Gemini 3.1 Flash Lite"),
        VisionModel(id: "qwen/qwen3.5-flash-02-23", name: "Qwen 3.5 Flash"),
        VisionModel(id: "qwen/qwen3.7-flash", name: "Qwen 3.7 Flash"),
        VisionModel(id: "qwen/qwen3.8-flash", name: "Qwen 3.8 Flash"),
        VisionModel(id: "anthropic/claude-haiku-5.5", name: "Claude Haiku 5.5"),
        VisionModel(id: "openai/gpt-5.4-nano", name: "GPT 5.4 Nano"),
    ]

    static func name(for id: String) -> String {
        presets.first { $0.id == id }?.name ?? id
    }
}
