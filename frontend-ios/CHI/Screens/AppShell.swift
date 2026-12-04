import Combine
import SwiftUI
import UIKit

/// The logged-in app: the current screen, a bottom tab bar (Home / Settings)
/// and the slide-in sidebar (cat picker, Home / Poops, Settings, Log out).
struct AppShell: View {
    @Environment(APIClient.self) private var api
    @State private var cats = CatStore()
    @State private var nav = AppNavigation()
    @State private var keyboardVisible = false

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                Group {
                    switch nav.screen {
                    case .home: HomeView()
                    case .poops: PoopsView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Hidden while typing so the keyboard doesn't push it up the screen.
                if !keyboardVisible {
                    TabBar()
                }
            }

            if nav.sidebarOpen {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { nav.sidebarOpen = false }
                    .accessibilityLabel("Close menu")
                    .accessibilityAddTraits(.isButton)
                    .transition(.opacity)
                    .zIndex(1)

                SidebarView()
                    .transition(.move(edge: .leading))
                    .zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.22), value: nav.sidebarOpen)
        .environment(cats)
        .environment(nav)
        .task {
            await cats.refresh(using: api)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
    }
}

private struct TabBar: View {
    @Environment(AppNavigation.self) private var nav

    var body: some View {
        HStack(spacing: 0) {
            item(.home, title: "Home", symbol: "house.fill")
            item(.settings, title: "Settings", symbol: "gearshape.fill")
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
        .background(Theme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }

    private func item(_ screen: AppScreen, title: String, symbol: String) -> some View {
        let active = nav.screen == screen
        return Button {
            nav.go(to: screen)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 20))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(active ? Theme.primary : Theme.textFaint)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
