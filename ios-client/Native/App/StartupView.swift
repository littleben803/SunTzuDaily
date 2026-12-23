import SwiftUI

struct StartupView: View {
    @EnvironmentObject private var settings: AppSettingsLibrary
    @AppStorage("onboarding.hasPresented") private var hasPresentedOnboarding = false
    @State private var showsOnboarding = false
    @State private var evaluatedOnboarding = false

    var body: some View {
        RootTabView(reportsTab: evaluatedOnboarding && !showsOnboarding)
            .onAppear {
                guard !evaluatedOnboarding else { return }
                evaluatedOnboarding = true
                // Present first-run onboarding without sliding it over the Today card.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    showsOnboarding = !hasPresentedOnboarding
                    #if DEBUG
                    showsOnboarding = showsOnboarding || settings.alwaysShowsOnboarding
                    #endif
                }
            }
            .fullScreenCover(isPresented: $showsOnboarding) {
                OnboardingView(onPresented: {
                    hasPresentedOnboarding = true
                }, onFinished: {
                    showsOnboarding = false
                })
                .interactiveDismissDisabled()
            }
    }
}
