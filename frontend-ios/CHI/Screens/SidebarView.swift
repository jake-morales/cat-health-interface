import SwiftUI

struct SidebarView: View {
    static let width: CGFloat = 280

    @Environment(AppNavigation.self) private var nav
    @Environment(CatStore.self) private var cats
    @Environment(AuthSession.self) private var session
    @State private var pickingCat = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            divider

            Button {
                pickingCat = true
            } label: {
                HStack(spacing: 10) {
                    CatAvatar(name: cats.selectedCat?.name, size: 36, filled: true)
                    Text(cats.selectedCat?.name ?? "Select a cat")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textFaint)
                }
                .padding(8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(12)
            .accessibilityLabel("Selected cat: \(cats.selectedCat?.name ?? "none"). Change cat")

            divider

            VStack(spacing: 4) {
                navItem("Home", screen: .home) { active in
                    Image(systemName: "house.fill").foregroundStyle(iconColor(active))
                }
                navItem("Poops", screen: .poops) { active in
                    PoopIcon(size: 17, color: iconColor(active))
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 16)

            Spacer(minLength: 0)

            divider
            VStack(spacing: 4) {
                navItem("Settings", screen: .settings) { active in
                    Image(systemName: "gearshape.fill").foregroundStyle(iconColor(active))
                }
                row(title: "Log out", active: false) {
                    Image(systemName: "rectangle.portrait.and.arrow.right").foregroundStyle(Theme.textMuted)
                } action: {
                    nav.sidebarOpen = false
                    session.signOut()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Theme.surface)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.border).frame(width: 1).ignoresSafeArea()
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.12), radius: 8, x: 2)
        .sheet(isPresented: $pickingCat) {
            CatPickerSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 16))
                .foregroundStyle(Theme.primary)
            Text("Cat Health")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
            Button {
                nav.sidebarOpen = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.textMuted)
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close menu")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var divider: some View {
        Rectangle().fill(Theme.divider).frame(height: 1)
    }

    private func iconColor(_ active: Bool) -> Color {
        active ? Theme.primaryDark : Theme.textMuted
    }

    private func navItem<Icon: View>(
        _ title: String,
        screen: AppScreen,
        @ViewBuilder icon: (Bool) -> Icon
    ) -> some View {
        let active = nav.screen == screen
        return row(title: title, active: active) {
            icon(active)
        } action: {
            nav.go(to: screen)
        }
    }

    private func row<Icon: View>(
        title: String,
        active: Bool,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon()
                    .font(.system(size: 16))
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(active ? Theme.primaryDark : Theme.textMuted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(active ? Theme.primarySoft : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct CatPickerSheet: View {
    @Environment(CatStore.self) private var cats
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Select a cat")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)

            if cats.cats.isEmpty {
                Text("No cats yet")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textFaint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(cats.cats) { cat in
                            option(for: cat)
                        }
                    }
                }
            }
        }
        .padding(16)
        .padding(.top, 12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func option(for cat: Cat) -> some View {
        let active = cats.selectedCatId == cat.id
        return Button {
            cats.select(cat.id)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                CatAvatar(name: cat.name, size: 28, filled: active)
                Text(cat.name)
                    .font(.system(size: 14, weight: active ? .medium : .regular))
                    .foregroundStyle(active ? Theme.primaryDark : Theme.textSecondary)
                Spacer(minLength: 0)
                if active {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.primaryDark)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(active ? Theme.primarySoft : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
