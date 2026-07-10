import SwiftUI
import RecallSocial
import RecallDesignSystem

// Цвета каталога: DTO из RecallSocial хранят hex (модуль без UI),
// SwiftUI-цвет — забота слоя представления.
extension CommunityDeck {
    var tint: Color { Color(dsHex: tintHex) }
}

extension CommunityCategory {
    var tint: Color { Color(dsHex: tintHex) }
}
