import SwiftUI

public extension EnvironmentValues {
    /// false — приложение работает на in-memory сторе (recovery-режим после сбоя
    /// открытия базы): фичи могут показать баннер «изменения не сохраняются».
    @Entry var isPersistentStore: Bool = true
}
