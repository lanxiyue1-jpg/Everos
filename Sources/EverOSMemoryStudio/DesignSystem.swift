import SwiftUI

/// Shared visual tokens so panels, cards, and chips read as one consistent
/// design instead of each view picking its own radius/material/shadow.
enum Studio {
    static let cornerRadius: CGFloat = 12
    static let smallCornerRadius: CGFloat = 8
    static let panelPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 16
}

/// Frosted "card" background used for panels — reads as modern/native on
/// macOS (uses system materials, so it adapts to light/dark and vibrancy
/// automatically) instead of a flat solid fill.
struct PanelBackground: ViewModifier {
    var cornerRadius: CGFloat = Studio.cornerRadius
    var padding: CGFloat = Studio.panelPadding

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.regularMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 2)
    }
}

extension View {
    func panelBackground(cornerRadius: CGFloat = Studio.cornerRadius, padding: CGFloat = Studio.panelPadding) -> some View {
        modifier(PanelBackground(cornerRadius: cornerRadius, padding: padding))
    }
}

/// Lifts a card slightly and brightens it on hover, the same "are you sure
/// this is clickable" affordance macOS System Settings and Music use for
/// their card grids.
struct HoverLift: ViewModifier {
    @State private var isHovering = false
    var scale: CGFloat = 1.015

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovering ? scale : 1)
            .brightness(isHovering ? 0.02 : 0)
            .shadow(color: .black.opacity(isHovering ? 0.12 : 0.05), radius: isHovering ? 10 : 5, x: 0, y: isHovering ? 4 : 2)
            .animation(.easeOut(duration: 0.15), value: isHovering)
            .onHover { isHovering = $0 }
    }
}

extension View {
    func hoverLift() -> some View {
        modifier(HoverLift())
    }
}
