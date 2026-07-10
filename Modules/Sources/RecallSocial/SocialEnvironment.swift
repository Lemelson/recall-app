#if canImport(SwiftUI)
import SwiftUI

// Environment-ключи социального слоя. Дефолты — несконфигурированные
// Supabase-бэкенды (честно бросают .notConfigured) и встроенный каталог:
// превью работают без инъекции, а боевую композицию (локальные бэкенды
// поверх SwiftData либо Supabase при наличии ключей) подставляет корень
// приложения через SocialStack — единственная точка выбора бэкенда.
public extension EnvironmentValues {
    @Entry var authBackend: any AuthBackend = SupabaseAuthBackend()
    @Entry var socialBackend: any SocialBackend = SupabaseSocialBackend()
    @Entry var communityCatalog: any CatalogProviding = BundledCatalog()
}
#endif
