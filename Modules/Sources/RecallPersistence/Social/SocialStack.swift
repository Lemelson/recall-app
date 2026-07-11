import Foundation
import SwiftData
import RecallSocial

/// ЕДИНСТВЕННАЯ точка выбора социальных бэкендов. Сейчас — ВСЕГДА локальные
/// реализации поверх SwiftData (профиль/рейтинги/лидерборд работают офлайн).
/// Supabase-скелеты (RecallSocial) сознательно НЕ выбираются даже при заданных
/// ключах: серверный API ещё не финализирован (catalog() намеренно бросает),
/// и автопереключение молча меняло бы работающий локальный слой на мёртвый.
/// Скелеты продолжают компилироваться и тестироваться; когда сервер будет
/// готов, выбор по `configuration.isConfigured` вернётся сюда одной правкой.
@MainActor
public enum SocialStack {
    public static func makeBackends(
        context: ModelContext,
        configuration: SocialConfiguration = .shared,
        catalog: any CatalogProviding = BundledCatalog()
    ) -> (auth: any AuthBackend, social: any SocialBackend) {
        // Параметр configuration сохранён: сюда вернётся выбор Supabase-скелетов.
        _ = configuration
        return (
            LocalAuthBackend(context: context),
            LocalSocialBackend(context: context, catalog: catalog)
        )
    }
}
