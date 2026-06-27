import SwiftUI
import RecallAppFeature

/// Тонкая точка входа. Вся композиция и DI живут в RecallAppFeature,
/// чтобы app-таргет оставался без логики и легко тестировался по частям.
@main
struct RecallApp: App {
    var body: some Scene {
        WindowGroup {
            RecallRootView()
        }
    }
}
