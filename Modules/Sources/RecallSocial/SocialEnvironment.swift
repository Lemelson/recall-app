#if canImport(SwiftUI)
import SwiftUI

// Environment-ключи социального слоя. Дефолты — несконфигурированные
// Supabase-бэкенды (честно бросают .notConfigured) и встроенный каталог:
// превью работают без инъекции, а боевую композицию (сейчас — всегда
// локальные бэкенды поверх SwiftData; Supabase-скелеты ждут финализации
// серверного API) подставляет корень приложения через SocialStack —
// единственную точку выбора бэкенда.
public extension EnvironmentValues {
    @Entry var authBackend: any AuthBackend = SupabaseAuthBackend()
    @Entry var socialBackend: any SocialBackend = SupabaseSocialBackend()
    @Entry var communityCatalog: any CatalogProviding = BundledCatalog()
}
#endif
