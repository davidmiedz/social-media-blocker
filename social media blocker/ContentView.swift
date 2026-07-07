//
//  ContentView.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 21/05/2026.
//

import SwiftUI

struct ContentView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some View {
        if hasCompletedOnboarding {
            HomeView()
        } else {
            OnboardingView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppSelectionStore())
        .environmentObject(BlockingManager())
        .environmentObject(SessionManager())
        .environmentObject(PurchaseManager())
}
