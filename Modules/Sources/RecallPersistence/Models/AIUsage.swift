import Foundation
import SwiftData

/// Пер-юзер расход ИИ за текущую неделю (для статистики и будущих лимитов/подписки).
/// Одна строка, обновляется и «прокручивается» при смене недели.
@Model
public final class AIUsage {
    public var id: UUID = UUID()
    /// Начало недели, к которой относится этот расход.
    public var weekStart: Date = Date.now
    /// Суммарная длительность транскрипций за неделю, сек.
    public var transcriptionSeconds: Double = 0
    /// Сколько раз вызывали генерацию карточек за неделю.
    public var generationRequests: Int = 0
    /// Потрачено токенов генерации за неделю (для будущих тарифов).
    public var tokensUsed: Int = 0

    public init() {}
}
