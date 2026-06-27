import Foundation

/// Оценка припоминания, которую пользователь ставит после раскрытия ответа.
/// Порядок кейсов = порядок кнопок слева направо в учебной сессии.
public enum Rating: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case again
    case hard
    case good
    case easy

    public var id: String { rawValue }

    /// Локализуемый заголовок кнопки.
    public var title: String {
        switch self {
        case .again: return "Again"
        case .hard:  return "Hard"
        case .good:  return "Good"
        case .easy:  return "Easy"
        }
    }

    /// «Положительная» ли оценка (для статистики и ветвлений алгоритма).
    public var isSuccess: Bool { self != .again }
}
