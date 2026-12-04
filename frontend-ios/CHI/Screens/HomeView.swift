import SwiftUI

struct HomeView: View {
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Cat Health")

            VStack(spacing: 8) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Theme.iconFaint)
                    .padding(.bottom, 8)
                    .accessibilityHidden(true)
                Text("Coming soon")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("This page is under construction.")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background)
    }
}
