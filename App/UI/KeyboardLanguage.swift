import SwiftUI

/// Which of the learner's keyboards a text field opens with.
enum KeyboardLanguage {
    /// Their Japanese keyboard, Kana or Romaji. Without one, whichever keyboard they used last.
    case japanese
    /// A keyboard that isn't Japanese, for a meaning or a note right after a Japanese field.
    case other
}

extension View {
    /// Put this on a text field itself. Only iOS: a Mac has one input source for everything, which the
    /// learner picks.
    @ViewBuilder
    func keyboard(_ language: KeyboardLanguage) -> some View {
        #if os(iOS)
        background { KeyboardLanguageMarker(language: language).accessibilityHidden(true) }
        #else
        self
        #endif
    }
}

#if os(iOS)
import ObjectiveC
import UIKit

/// SwiftUI can't choose a keyboard's language; UIKit asks the focused field for its `textInputMode`. This
/// invisible view lies behind a SwiftUI field, finds the UIKit field in the same place and marks it.
private struct KeyboardLanguageMarker: UIViewRepresentable {
    let language: KeyboardLanguage

    func makeUIView(context: Context) -> KeyboardLanguageMarkerView {
        KeyboardInputModes.install()
        return KeyboardLanguageMarkerView(language: language)
    }

    func updateUIView(_ view: KeyboardLanguageMarkerView, context: Context) {
        view.language = language
    }
}

private final class KeyboardLanguageMarkerView: UIView {
    var language: KeyboardLanguage {
        didSet { if language != oldValue { mark() } }
    }
    private weak var field: UIView?

    init(language: KeyboardLanguage) {
        self.language = language
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            field?.keyboardLanguage = nil
            field = nil
        } else {
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        mark()
    }

    private func mark() {
        guard let window else { return }
        let found = field?.window === window ? field : fieldInFront()
        guard let found else { return }
        field = found
        guard found.keyboardLanguage != language else { return }
        found.keyboardLanguage = language
        // Already typing: the keyboard is only chosen again when the field asks for it.
        if found.isFirstResponder { found.reloadInputViews() }
    }

    /// The text field or text view whose middle is inside this view, from the closest ancestor that has one.
    private func fieldInFront() -> UIView? {
        let area = convert(bounds, to: nil).insetBy(dx: -1, dy: -1)
        var ancestor = superview
        while let current = ancestor {
            if let field = current.textFields.first(where: {
                let frame = $0.convert($0.bounds, to: nil)
                return area.contains(CGPoint(x: frame.midX, y: frame.midY))
            }) { return field }
            ancestor = current.superview
        }
        return nil
    }
}

private extension UIView {
    var textFields: [UIView] {
        if self is UITextField || self is UITextView { return [self] }
        return subviews.flatMap(\.textFields)
    }
}

private extension UIResponder {
    private static let languageKey = malloc(1)!

    /// The keyboard this field opens with; nil leaves it to the system.
    var keyboardLanguage: KeyboardLanguage? {
        get { objc_getAssociatedObject(self, Self.languageKey) as? KeyboardLanguage }
        set { objc_setAssociatedObject(self, Self.languageKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}

/// Answers `textInputMode` for marked fields. All others keep the system's answer.
@MainActor
private enum KeyboardInputModes {
    private static var isInstalled = false
    /// The keyboard last used of each kind, so someone with both Kana and Romaji gets the one they switched to.
    private static var lastUsed: [KeyboardLanguage: UITextInputMode] = [:]

    static func install() {
        guard !isInstalled else { return }
        isInstalled = true
        override(in: UITextField.self)
        override(in: UITextView.self)
        NotificationCenter.default.addObserver(
            forName: UITextInputMode.currentInputModeDidChangeNotification, object: nil, queue: .main
        ) { notification in
            nonisolated(unsafe) let mode = notification.object as? UITextInputMode
            MainActor.assumeIsolated {
                if let mode, let language = language(of: mode) { lastUsed[language] = mode }
            }
        }
    }

    private static func override(in type: AnyClass) {
        typealias Getter = @convention(c) (UIResponder, Selector) -> UITextInputMode?
        let selector = #selector(getter: UIResponder.textInputMode)
        guard let method = class_getInstanceMethod(type, selector) else { return }
        let original = unsafeBitCast(method_getImplementation(method), to: Getter.self)
        let block: @convention(block) @MainActor (UIResponder) -> UITextInputMode? = { responder in
            responder.keyboardLanguage.flatMap(mode) ?? original(responder, selector)
        }
        class_replaceMethod(type, selector, imp_implementationWithBlock(block), method_getTypeEncoding(method))
    }

    private static func mode(for language: KeyboardLanguage) -> UITextInputMode? {
        let modes = UITextInputMode.activeInputModes.filter { self.language(of: $0) == language }
        if let last = lastUsed[language], modes.contains(last) { return last }
        return modes.first
    }

    /// nil for emoji and dictation, which are no language's keyboard.
    private static func language(of mode: UITextInputMode) -> KeyboardLanguage? {
        guard let code = mode.primaryLanguage, code != "emoji", code != "dictation" else { return nil }
        return code.hasPrefix("ja") ? .japanese : .other
    }
}
#endif
