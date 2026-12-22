import SwiftUI

struct ContentView: View {
    @StateObject private var speaker = Speaker()

    var body: some View {
        VStack(spacing: 24) {
            Text("LiveDescribe")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)

            Text(speaker.status)
                .font(.title2)
                .accessibilityIdentifier("status")

            Button {
                speaker.speak("LiveDescribe is working on your iPhone.")
            } label: {
                Text("Speak test")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.yellow, in: RoundedRectangle(cornerRadius: 24))
            }
            .accessibilityHint("Speaks a short test sentence")
        }
        .padding()
    }
}
