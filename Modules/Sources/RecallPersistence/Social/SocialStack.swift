import Foundation
import SwiftData
import RecallSharing
import RecallSocial

/// Единственная точка выбора социальных бэкендов. Валидная HTTPS Supabase-
/// конфигурация включает remote auth/community; без неё приложение остаётся
/// на полностью рабочем локальном SwiftData-слое.
@MainActor
public enum SocialStack {
    public static func makeBackends(
        context: ModelContext,
        configuration: SocialConfiguration = .shared,
        catalog: any CatalogProviding = BundledCatalog()
    ) -> (auth: any AuthBackend, social: any SocialBackend) {
        if configuration.isConfigured {
            let sessionStore = KeychainAuthSessionStore()
            let auth = SupabaseAuthBackend(
                configuration: configuration,
                sessionStore: sessionStore
            )
            SharingConfiguration.shared.setAccessTokenProvider(auth)
            return (
                auth,
                SupabaseSocialBackend(configuration: configuration, sessionStore: sessionStore)
            )
        }
        SharingConfiguration.shared.setAccessTokenProvider(nil)
        return (
            LocalAuthBackend(context: context),
            LocalSocialBackend(context: context, catalog: catalog)
        )
    }
}
