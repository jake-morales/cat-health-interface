import SwiftUI

// MARK: - Modifiers

private struct CardModifier: ViewModifier {
    let radius: CGFloat
    let borderColor: Color
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius).strokeBorder(borderColor, lineWidth: 1)
            }
    }
}

private struct InputModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 14))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.inputBorder, lineWidth: 1)
            }
    }
}

extension View {
    /// White rounded card with a hairline border.
    func card(radius: CGFloat = 16, borderColor: Color = Theme.border, padding: CGFloat = 16) -> some View {
        modifier(CardModifier(radius: radius, borderColor: borderColor, padding: padding))
    }

    /// Bordered text input look.
    func inputStyle() -> some View {
        modifier(InputModifier())
    }
}

// MARK: - Buttons

/// Filled indigo button. `compact` is the small inline "Save" variant.
struct PrimaryButton: View {
    let title: String
    var loading = false
    var compact = false
    let action: () -> Void

    init(_ title: String, loading: Bool = false, compact: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.loading = loading
        self.compact = compact
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(loading ? 0 : 1)
                if loading {
                    ProgressView().tint(.white)
                }
            }
            .font(.system(size: compact ? 14 : 16, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(minWidth: compact ? 64 : nil)
            .frame(maxWidth: compact ? nil : CGFloat.infinity)
            .padding(.vertical, compact ? 8 : 12)
            .padding(.horizontal, 16)
            .background(Theme.primary, in: RoundedRectangle(cornerRadius: 8))
            .opacity(loading ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(loading)
    }
}

/// Small filled button used in screen headers ("+ Add").
struct HeaderButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Theme.primary, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

/// Text-only button ("Edit", "Delete", "Cancel").
struct TextButton: View {
    let title: String
    var color: Color = Theme.textMuted
    var weight: Font.Weight = .regular
    let action: () -> Void

    init(_ title: String, color: Color = Theme.textMuted, weight: Font.Weight = .regular, action: @escaping () -> Void) {
        self.title = title
        self.color = color
        self.weight = weight
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: weight))
                .foregroundStyle(color)
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Layout pieces

struct LabeledField<Content: View>: View {
    let label: String
    var required = false
    let content: Content

    init(_ label: String, required: Bool = false, @ViewBuilder content: () -> Content) {
        self.label = label
        self.required = required
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text(label)
                if required {
                    Text("*").foregroundStyle(Theme.danger)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ErrorText: View {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var body: some View {
        Text(message)
            .font(.system(size: 13))
            .foregroundStyle(Theme.error)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// White bar at the top of each screen, with the sidebar button on the left.
struct ScreenHeader<Trailing: View>: View {
    @Environment(AppNavigation.self) private var nav

    let title: String
    var subtitle: String?
    var showsMenu: Bool
    let trailing: Trailing

    init(title: String, subtitle: String? = nil, showsMenu: Bool = true, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.showsMenu = showsMenu
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            if showsMenu {
                Button {
                    nav.sidebarOpen = true
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open menu")
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 56)
        .background(Theme.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, showsMenu: Bool = true) {
        self.init(title: title, subtitle: subtitle, showsMenu: showsMenu) { EmptyView() }
    }
}

/// Circle with the cat's initial.
struct CatAvatar: View {
    let name: String?
    var size: CGFloat = 32
    var filled = false

    var body: some View {
        Text(initial)
            .font(.system(size: size * 0.44, weight: .bold))
            .foregroundStyle(filled ? Color.white : Theme.primaryDark)
            .frame(width: size, height: size)
            .background(filled ? Theme.primary : Theme.primaryTint, in: Circle())
            .accessibilityHidden(true)
    }

    private var initial: String {
        guard let first = name?.first else { return "?" }
        return String(first).uppercased()
    }
}

/// Small square colour swatch for a hardness value.
struct Swatch: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(color)
            .frame(width: 10, height: 10)
            .accessibilityHidden(true)
    }
}

/// Centered icon + message for empty screens.
struct EmptyState<Icon: View>: View {
    let message: String
    let icon: Icon

    init(_ message: String, @ViewBuilder icon: () -> Icon) {
        self.message = message
        self.icon = icon()
    }

    var body: some View {
        VStack(spacing: 12) {
            icon
            Text(message)
                .font(.system(size: 16))
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
        .padding(.horizontal, 24)
    }
}
