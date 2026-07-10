import Foundation
import SwiftData
import RecallSocial

/// ЕДИНСТВЕННАЯ точка выбора социальных бэкендов: пока Supabase-ключи не
/// заданы — локальные реализации поверх SwiftData (профиль/рейтинги/лидерборд
/// работают офлайн прямо сейчас); появились ключи — Supabase-скелеты, и UI
/// этого не замечает, потому что говорит только с протоколами.
@MainActor
public enum SocialStack {
    public static func makeBackends(
        context: ModelContext,
        configuration: SocialConfiguration = .shared,
        catalog: any CatalogProviding = BundledCatalog()
    ) -> (auth: any AuthBackend, social: any SocialBackend) {
        if configuration.isConfigured {
            return (
                SupabaseAuthBackend(configuration: configuration),
                SupabaseSocialBackend(configuration: configuration)
            )
        }
        return (
            LocalAuthBackend(context: context),
            LocalSocialBackend(context: context, catalog: catalog)
        )
    }
}
