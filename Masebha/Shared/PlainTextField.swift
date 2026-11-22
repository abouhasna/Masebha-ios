import SwiftUI
import UIKit

/// A one-line text box built on UIKit's UITextField (≈ an EditText).
///
/// Why not SwiftUI's TextField: on iOS 27, in an app shown right to left (Arabic), it draws typed
/// digits and Latin letters far outside the box, so the box looks empty while typing (Apple bug
/// FB25410049, reported on the developer forums). UIKit's text box is not affected.
/// Multi-line fields (`axis: .vertical`) use a different iOS component and stay in SwiftUI.
struct PlainTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    /// For UI tests.
    let identifier: String
    var keyboard: UIKeyboardType = .default
    var size: CGFloat = 18
    /// The text sits on the reading side (the right in Arabic); `trailing` puts it on the other side.
    var trailing = false
    var textColor: UIColor = .label

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        field.adjustsFontForContentSizeCategory = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.text = $text
        let rightToLeft = context.environment.layoutDirection == .rightToLeft
        field.semanticContentAttribute = rightToLeft ? .forceRightToLeft : .forceLeftToRight
        field.textAlignment = trailing ? (rightToLeft ? .left : .right) : .natural
        // The app font, scaling with the system text size like the rest of the app.
        let family = context.environment.appFontFamily
        let base = UIFont(name: family.postScriptName(.regular), size: size) ?? .systemFont(ofSize: size)
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: base, maximumPointSize: size * 1.4)
        field.font = font
        field.textColor = textColor
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder, attributes: [.foregroundColor: UIColor.placeholderText, .font: font])
        field.keyboardType = keyboard
        field.accessibilityIdentifier = identifier
        // Never overwrite text the keyboard is still composing.
        if field.markedTextRange == nil, field.text != text {
            field.text = text
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UITextField, context: Context) -> CGSize? {
        let natural = field.intrinsicContentSize
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? max(natural.width, 44)
        return CGSize(width: width, height: natural.height)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        @objc func textChanged(_ field: UITextField) {
            text.wrappedValue = field.text ?? ""
        }

        /// Return closes the keyboard, like SwiftUI's one-line TextField.
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}
