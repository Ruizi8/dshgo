import SwiftUI

@main
@MainActor
struct DSHGoApp: App {
    @StateObject private var model = ChatModel()
    @State private var showSettings = false

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                ChatView(model: model, showSettings: $showSettings)
                    .navigationTitle("DSH Go")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                model.reset()
                            } label: {
                                Image(systemName: "square.and.pencil")
                            }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showSettings = true
                            } label: {
                                Image(systemName: "gearshape")
                            }
                        }
                    }
                    .sheet(isPresented: $showSettings) {
                        SettingsView(config: $model.config) {
                            model.reloadConfig()
                        }
                    }
            }
            .preferredColorScheme(.dark)
        }
    }
}
