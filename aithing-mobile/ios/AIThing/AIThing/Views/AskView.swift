import SwiftUI

struct AskView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("No Model Installed", systemImage: "text.bubble")
            } description: {
                Text("Ask needs a model that runs on this iPhone. Downloading one isn’t possible in this early build.")
            }
            .navigationTitle("Ask")
        }
    }
}
