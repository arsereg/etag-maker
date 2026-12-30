import ImagePlayground
import SwiftUI

/// Creates a logo with Apple's Image Playground, which the system shows in its own sheet.
enum ImageCreation {
    /// False on iPhones without Apple Intelligence, or where it is turned off.
    @MainActor static var isAvailable: Bool {
        #if DEBUG
        if isSimulated { return true }
        #endif
        if #available(iOS 18.1, *) { return ImagePlaygroundViewController.isAvailable }
        return false
    }

    /// What the user asked for, plus a look that survives the conversion to black and white.
    static func concepts(for description: String) -> [String] {
        let description = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let look = "simple bold logo with thick black lines on a plain white background"
        return description.isEmpty ? [look] : [description, look]
    }

    #if DEBUG
    /// `-simulateImages YES` shows what would be sent to Image Playground, which the Simulator doesn't have.
    static var isSimulated: Bool { UserDefaults.standard.bool(forKey: "simulateImages") }
    #endif
}

extension View {
    func imageCreationSheet(
        isPresented: Binding<Bool>, description: String, onCompletion: @escaping (URL) -> Void
    ) -> some View {
        modifier(ImageCreationSheet(isPresented: isPresented, description: description, onCompletion: onCompletion))
    }
}

private struct ImageCreationSheet: ViewModifier {
    @Binding var isPresented: Bool
    let description: String
    let onCompletion: (URL) -> Void

    func body(content: Content) -> some View {
        #if DEBUG
        if ImageCreation.isSimulated {
            content.sheet(isPresented: $isPresented) {
                Text(ImageCreation.concepts(for: description).joined(separator: " + "))
            }
        } else {
            playground(content)
        }
        #else
        playground(content)
        #endif
    }

    @ViewBuilder private func playground(_ content: Content) -> some View {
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
            concepts: ImageCreation.concepts(for: description).map { .text($0) },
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
