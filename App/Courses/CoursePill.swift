import SwiftUI

/// A small state pill beside a course or a lesson: "New" (filled with `button`), "Updated" (outlined in
/// ink), or a quiet one such as "Edited".
struct CoursePill: View {
    enum Style { case filled, outlined, quiet }

    let title: String
    let style: Style
    @Environment(\.palette) private var palette

    init(_ title: String, style: Style) {
        self.title = title
        self.style = style
    }

    static var new: CoursePill { CoursePill("New", style: .filled) }
    static var updated: CoursePill { CoursePill("Updated", style: .outlined) }

    var body: some View {
        Text(title)
            .font(.caption2.weight(style == .quiet ? .semibold : .bold))
            .foregroundStyle(ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(style == .filled ? palette.button : .clear, in: Capsule())
            .overlay {
                if style != .filled {
                    Capsule().strokeBorder(style == .outlined ? palette.ink : palette.rule, lineWidth: 1)
                }
            }
            .fixedSize()
    }

    private var ink: Color {
        switch style {
        case .filled: palette.onButton
        case .outlined: palette.ink
        case .quiet: palette.muted
        }
    }
}

#if DEBUG
private struct PillSamples: View {
    var body: some View {
        HStack {
            CoursePill.new
            CoursePill.updated
            CoursePill("Edited", style: .quiet)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .paperBackground()
        .themedRoot()
    }
}

#Preview("Pills, light") { PillSamples() }
#Preview("Pills, dark") { PillSamples().preferredColorScheme(.dark) }
#endif
