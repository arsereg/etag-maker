import ImagePlayground
import SwiftUI

/// Creates a logo with Apple's Image Playground, which the system shows in its own sheet.
enum ImageCreation {
    /// False on iPhones without Apple Intelligence, or where it is turned off.
    @MainActor static var isAvailable: Bool {
        if #available(iOS 18.1, *) { ImagePlaygroundViewController.isAvailable } else { false }
    }

    /// The description to start from. Flat shapes on white survive the conversion to black and white.
    static func concepts(for beerName: String) -> [String] {
        let look = "simple bold logo with thick black lines on a plain white background"
        return beerName.isEmpty ? [look] : [beerName, look]
    }
}

extension View {
    func imageCreationSheet(
        isPresented: Binding<Bool>, beerName: String, onCompletion: @escaping (URL) -> Void
    ) -> some View {
        modifier(ImageCreationSheet(isPresented: isPresented, beerName: beerName, onCompletion: onCompletion))
    }
}

private struct ImageCreationSheet: ViewModifier {
    @Binding var isPresented: Bool
    let beerName: String
    let onCompletion: (URL) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            sheet(on: content)
                .imagePlaygroundGenerationStyle(.sketch)
                .imagePlaygroundOptions(options)
        } else if #available(iOS 18.4, *) {
            sheet(on: content).imagePlaygroundGenerationStyle(.sketch)
        } else if #available(iOS 18.1, *) {
            sheet(on: content)
        } else {
            content
        }
    }

    @available(iOS 18.1, *)
    private func sheet(on content: Content) -> some View {
        content.imagePlaygroundSheet(
            isPresented: $isPresented,
            concepts: ImageCreation.concepts(for: beerName).map { .text($0) },
            onCompletion: onCompletion
        )
    }

    @available(iOS 27, *)
    private var options: ImagePlaygroundOptions {
        var options = ImagePlaygroundOptions()
        options.personalization = .disabled
        // About the shape of the logo's space on a full label.
        options.sizeSpecification = .closest(to: CGSize(width: 1200, height: 900))
        return options
    }
}
