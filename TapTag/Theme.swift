import SwiftUI
import TapTagKit

enum Theme {
    static let background = Color(rgb(0x0B0603))
    static let foreground = Color(rgb(0xFFF6DD))
    static let foam = Color(rgb(0xFFF6DD))
    /// Foam with beer still in it.
    static let wetFoam = Color(rgb(0xEBCB8C))
    /// The beer where the glass is thickest.
    static let amber = Color(rgb(0xD97A06))
    /// Golden beer: light at the top and deeper at the bottom.
    static let beer = [Color(rgb(0xFFD65A)), Color(rgb(0xF09A12))]
    /// Text and main buttons on beer or foam.
    static let ink = Color(rgb(0x3A2200))
    static let destructive = Color(rgb(0xFF9C8F))

    /// Beer names, numbers and headings.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        LabelFont.register()
        return .custom(LabelFont.name, size: size, relativeTo: style)
    }

    /// All other text. The font has one weight, and its small letters are small capitals.
    static func text(_ style: Font.TextStyle = .body) -> Font {
        let size: CGFloat = switch style {
        case .headline: 20
        case .subheadline: 16
        case .footnote: 15
        default: 18
        }
        return display(size, relativeTo: style)
    }

    static func rgb(_ hex: UInt32) -> SIMD3<Double> {
        SIMD3(Double(hex >> 16 & 0xFF), Double(hex >> 8 & 0xFF), Double(hex & 0xFF)) / 255
    }
}

extension Color {
    init(_ rgb: SIMD3<Double>) { self.init(red: rgb.x, green: rgb.y, blue: rgb.z) }
}

/// A screen's main action: solid and dark, with golden text.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.text(.headline))
            .frame(maxWidth: .infinity, minHeight: 62)
            .foregroundStyle(Theme.beer[0])
            .background(Theme.ink, in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// Every other action: glass, with the beer behind it.
struct GlassButtonStyle: ButtonStyle {
    var minHeight: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.text(.body))
            .padding(.horizontal, 22)
            .frame(minHeight: minHeight)
            .foregroundStyle(.white)
            .glass(in: Capsule(), tint: .black.opacity(0.45), isInteractive: true)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

struct IconButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .glass(in: Circle(), tint: .black.opacity(0.45), isInteractive: true)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

extension View {
    /// Liquid Glass, or a frosted material before iOS 26.
    @ViewBuilder func glass(in shape: some InsettableShape, tint: Color? = nil, isInteractive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(isInteractive), in: shape)
        } else {
            background(tint ?? .clear, in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(LinearGradient(
                        colors: [.white.opacity(0.35), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom
                    ))
                }
        }
    }

    /// Dark glass that keeps status text readable over the beer.
    func statusCard() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.foreground)
            .glass(in: RoundedRectangle(cornerRadius: 28, style: .continuous), tint: .black.opacity(0.72))
    }

    func bar() -> some View { padding(.horizontal, 20).padding(.vertical, 10) }
}

/// A heading and what to do, readable in and out of the beer.
struct ScreenTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.display(40))
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(Theme.text(.body)).opacity(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .inked()
    }
}

/// A big text field written straight onto the beer.
struct BeerField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var size: CGFloat = 46
    /// Shown under the value, such as its unit.
    var caption: String?
    var error: String?
    var keyboard = UIKeyboardType.default
    var alignment = TextAlignment.leading
    /// Holds the label of the field being typed in.
    let focus: FocusState<String?>.Binding
    var focusesOnAppear = false
    var onSubmit: () -> Void = {}

    var body: some View {
        VStack(alignment: alignment == .center ? .center : .leading, spacing: 4) {
            TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(Theme.foreground.opacity(0.35)))
                .font(Theme.display(size))
                .multilineTextAlignment(alignment)
                .minimumScaleFactor(0.5)
                .tint(Theme.foreground)
                .keyboardType(keyboard)
                .submitLabel(.next)
                .onSubmit(onSubmit)
                .focused(focus, equals: label)
                .frame(minHeight: 56)
                .accessibilityIdentifier(label)
                .accessibilityHint(error ?? "")
            if let caption {
                Text(caption).font(Theme.text(.headline)).accessibilityHidden(true)
            }
            if let error {
                Text(error)
                    .font(Theme.text(.footnote))
                    .multilineTextAlignment(alignment)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = label }
        .inked()
        .onAppear { if focusesOnAppear { focus.wrappedValue = label } }
    }
}

struct SegmentedToggle<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(Theme.text(.body))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(isSelected ? Theme.beer[0] : .white)
                        .background {
                            if isSelected {
                                Capsule().fill(Theme.ink).matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .glass(in: Capsule(), tint: .black.opacity(0.45))
        .animation(.snappy(duration: 0.25), value: selection)
    }
}

extension View {
    /// Fades out what scrolls past the top, behind the bar, instead of cutting it off.
    func fadingTop() -> some View {
        let height = 22.0
        return contentMargins(.top, height, for: .scrollContent)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: height)
                    Color.black
                }
                // Below, the content goes on behind the buttons.
                .padding(.bottom, -400)
            }
            .padding(.top, -height)
    }
}
