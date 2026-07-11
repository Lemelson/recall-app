import Foundation
import SwiftData

// Fetch-or-insert единственной строки настроек. До первого открытия Settings
// строки нет, и запись флагов через `settingsRows.first?` молча уходила
// в никуда (напр. «Turn on & publish» на свежей установке не включал тумблер).
// Общая точка для SettingsView.ensureSettings и гейтов публикации.
public extension UserSettings {
    /// Возвращает единственную строку настроек, создавая её при отсутствии.
    /// `context.save()` — на вызывающем: он всё равно пишет поля и сохраняет.
    @MainActor
    @discardableResult
    static func ensure(in context: ModelContext) -> UserSettings {
        var descriptor = FetchDescriptor<UserSettings>()
        descriptor.fetchLimit = 1
        if let existing = (try? context.fetch(descriptor))?.first { return existing }
        let settings = UserSettings()
        context.insert(settings)
        return settings
    }
}
