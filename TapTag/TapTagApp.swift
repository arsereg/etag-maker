import SwiftUI

@main
struct TapTagApp: App {
    @State private var model = LabelModel.launch()

    var body: some Scene {
        WindowGroup { ContentView(model: model) }
    }
}
