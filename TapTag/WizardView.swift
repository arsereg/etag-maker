import PhotosUI
import SwiftUI
import TapTagKit

/// One step of creating or editing a label.
struct WizardView: View {
    @Bindable var model: LabelModel
    let step: WizardStep
    @State private var isConfirmingClose = false
    @FocusState private var focus: String?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                StepIndicator(current: step.rawValue + 1)
                HStack {
                    IconButton(title: "Close", systemImage: "xmark") {
                        if model.hasUnsavedEdits { isConfirmingClose = true } else { model.closeWizard() }
                    }
                    Spacer()
                }
            }
            .bar()
            ScrollView {
                // Fields come first, so the keyboard doesn't cover them.
                VStack(alignment: .leading, spacing: 30) {
                    ScreenTitle(title: title, subtitle: subtitle)
                    fields
                    FramedLabel(bitmap: model.wizardBitmap, scale: 1).frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .fadingTop()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                if let error = model.storageError {
                    Text(error).font(Theme.text(.subheadline)).foregroundStyle(Theme.destructive).statusCard()
                }
                HStack(spacing: 12) {
                    if step != .name {
                        Button("Back") { model.previousStep() }
                            .buttonStyle(GlassButtonStyle(minHeight: 62))
                    }
                    Button(nextTitle) { model.nextStep() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!model.canContinue)
                        .accessibilityIdentifier("Next step")
                }
            }
            .bar()
        }
        .alert("Discard your changes?", isPresented: $isConfirmingClose) {
            Button("Discard changes", role: .destructive) { model.closeWizard() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("The stored label will stay as it was.")
        }
    }

    private var title: String {
        switch step {
        case .name: "What's the beer?"
        case .strength: "How strong is it?"
        case .logo: "Add a logo"
        }
    }

    private var subtitle: String {
        switch step {
        case .name: "Only the name is needed."
        case .strength: "Leave out anything you don't want on the label."
        case .logo: "A logo or picture, if you have one."
        }
    }

    private var nextTitle: String {
        switch step {
        case .name: "Next"
        case .strength: model.details.ibuText.isEmpty && model.details.abvText.isEmpty ? "Skip" : "Next"
        case .logo: "Save label"
        }
    }

    @ViewBuilder private var fields: some View {
        switch step {
        case .name:
            VStack(alignment: .leading, spacing: 14) {
                BeerField(
                    label: "Beer name", placeholder: "Hop Lantern", text: $model.details.name,
                    error: model.details.nameError, focus: $focus, focusesOnAppear: model.details.name.isEmpty,
                    onSubmit: { focus = "Brewery" }
                )
                originField(
                    "Brewery", placeholder: "North Pier Brewing", value: \.brewery, error: model.details.breweryError
                ) { focus = "Style" }
                originField(
                    "Style", placeholder: "West Coast IPA", value: \.style, error: model.details.styleError
                ) { model.nextStep() }
            }
            .padding(.top, 14)
        case .strength:
            HStack(alignment: .top, spacing: 12) {
                BeerField(
                    label: "IBU", placeholder: "65", text: $model.details.ibuText, size: 76, caption: "IBU",
                    error: model.details.ibuError, keyboard: .numberPad, alignment: .center, focus: $focus
                )
                BeerField(
                    label: "Alcohol %", placeholder: "6.8", text: $model.details.abvText, size: 76,
                    caption: "% alcohol", error: model.details.abvError, keyboard: .decimalPad, alignment: .center,
                    focus: $focus
                )
            }
            .padding(.top, 14)
        case .logo:
            LogoControls(model: model)
        }
    }

    /// The brewery or the style, with those used before to choose from.
    private func originField(
        _ label: String, placeholder: String, value: WritableKeyPath<BeerDetails, String>, error: String?,
        onSubmit: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BeerField(
                label: label, placeholder: placeholder, text: $model.details[dynamicMember: value], size: 30,
                caption: label, error: error, focus: $focus, onSubmit: onSubmit
            )
            let suggestions = model.labels.suggestions(for: value, typed: model.details[keyPath: value])
            if focus == label, !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions.prefix(6), id: \.self) { suggestion in
                            Button(suggestion) {
                                model.details[keyPath: value] = suggestion
                                if label == "Brewery" { focus = "Style" }
                            }
                            .buttonStyle(GlassButtonStyle(minHeight: 44))
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -24)
            }
        }
    }
}

private struct LogoControls: View {
    @Bindable var model: LabelModel
    @State private var isPickingPhoto = false
    @State private var isPickingFile = false
    @State private var isDescribingImage = false
    @State private var isCreatingImage = false
    @State private var imageDescription = ""
    @State private var photo: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Menu {
                    Button("Photo library", systemImage: "photo") { isPickingPhoto = true }
                    Button("Files", systemImage: "folder") { isPickingFile = true }
                    if ImageCreation.isAvailable {
                        Button("Create with AI", systemImage: "sparkles") { isDescribingImage = true }
                    }
                } label: {
                    Text(model.logo == nil ? "Choose logo" : "Replace")
                }
                .menuStyle(.button)
                .buttonStyle(GlassButtonStyle())
                if model.logo != nil {
                    Button("Remove") { model.removeLogo() }
                        .buttonStyle(GlassButtonStyle())
                }
            }
            if let error = model.logoError {
                Text(error).font(Theme.text(.subheadline)).inked()
            }
            if model.logo != nil {
                SegmentedToggle(
                    options: [(LogoStyle.lineArt, "Line art"), (.photo, "Photo")], selection: $model.logoStyle
                )
                Text(model.logoStyle == .lineArt
                    ? "Solid black and white. Best for flat logos."
                    : "Simulates grays with dots. Best for photos.")
                    .font(Theme.text(.subheadline))
                    .inked()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .alert("What should the logo show?", isPresented: $isDescribingImage) {
            TextField("A fox holding a hop", text: $imageDescription)
            Button("Cancel", role: .cancel) {}
            Button("Create") { isCreatingImage = true }
                .disabled(imageDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Describe anything you like. The black and white style is added for you.")
        }
        .imageCreationSheet(isPresented: $isCreatingImage, description: imageDescription) { url in
            model.setLogo(from: try? Data(contentsOf: url))
        }
        .photosPicker(isPresented: $isPickingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task { model.setLogo(from: try? await item.loadTransferable(type: Data.self)) }
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else {
                model.setLogo(from: nil)
                return
            }
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            model.setLogo(from: try? Data(contentsOf: url))
        }
    }
}
