#if canImport(SwiftUI)
import SwiftUI

// Environment defaults are unconfigured Supabase clients (which fail with
// `.notConfigured`) plus the bundled catalog, so isolated previews never make
// accidental network calls. The app root replaces them through SocialStack:
// valid HTTPS Supabase settings select production remote backends, otherwise
// the complete local SwiftData implementations remain active.
public extension EnvironmentValues {
    @Entry var authBackend: any AuthBackend = SupabaseAuthBackend()
    @Entry var socialBackend: any SocialBackend = SupabaseSocialBackend()
    @Entry var communityCatalog: any CatalogProviding = BundledCatalog()
}
#endif
