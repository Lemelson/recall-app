import Foundation
import SwiftData
import Testing
import RecallCore
import RecallScheduling
import RecallSharing
@testable import RecallPersistence

@MainActor
@Suite("Shipped Serbian Recall decks", .serialized)
struct SerbianDeckArtifactTests {
    private let artifacts: [(name: String, count: Int, limit: Int)] = [
        ("Serbian-01-Survival", 90, 10),
        ("Serbian-02-Social", 45, 6),
        ("Serbian-03-Dating", 30, 4),
    ]

    @Test("Actual files decode, install, schedule both directions, and round-trip")
    func artifactsInstallEndToEnd() throws {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        let context = container.mainContext
        defer { withExtendedLifetime(container) {} }

        for artifact in artifacts {
            let url = try #require(Bundle.module.url(
                forResource: artifact.name,
                withExtension: "recalldeck",
                subdirectory: "SerbianDecks"
            ))
            let shared = try RecallDeckFile.decode(try Data(contentsOf: url))
            #expect(shared.formatVersion == SharedDeck.currentFormatVersion)
            #expect(shared.noteTypeID == NoteTypeIdentifier.serbianTravel.rawValue)
            #expect(shared.schedulerType == SchedulerIdentifier.language.rawValue)
            #expect(shared.newCardsPerDayLimit == artifact.limit)
            #expect(shared.cards.count == artifact.count)
            #expect(shared.cards.allSatisfy { $0.reverse == true })

            let latin = shared.cards.compactMap { $0.fields["serbianLatin"] }
            let russian = shared.cards.compactMap { $0.fields["cueRU"] }
            #expect(Set(latin.map { $0.lowercased() }).count == artifact.count)
            #expect(Set(russian.map { $0.lowercased() }).count == artifact.count)
            for card in shared.cards {
                let fields = card.fields
                #expect(fields["cueRU"]?.isEmpty == false)
                #expect(fields["cueEN"]?.isEmpty == false)
                #expect(fields["serbianLatin"]?.isEmpty == false)
                #expect(fields["serbianCyrillic"] == cyrillic(fields["serbianLatin"] ?? ""))
                #expect(fields["pronunciation"]?.hasPrefix("≈ ") == true)
                #expect(fields["usage"]?.isEmpty == false)
            }

            let installed = try DeckSharingService(context: context).install(shared)
            #expect(installed.cards.count == artifact.count)
            #expect(installed.cards.allSatisfy { Set($0.reviewStates.map(\.direction)) == [.forward, .reverse] })
            #expect(installed.newCardsPerDayLimit == artifact.limit)
            #expect(installed.schedulerType == .language)
            #expect(SchedulingService(context: context).todayQueue(for: installed).count == artifact.limit)

            let exported = DeckSharingService(context: context).export(installed, summary: shared.summary)
            let decodedAgain = try RecallDeckFile.decode(try RecallDeckFile.encode(exported))
            #expect(decodedAgain.cards.count == artifact.count)
            #expect(decodedAgain.cards.allSatisfy { $0.reverse == true })
            #expect(decodedAgain.cards.allSatisfy { $0.fields["serbianLatin"]?.isEmpty == false })
        }
    }

    private func cyrillic(_ text: String) -> String {
        var result = text
        for (latin, cyrillic) in [
            ("DŽ", "Џ"), ("Dž", "Џ"), ("dž", "џ"),
            ("LJ", "Љ"), ("Lj", "Љ"), ("lj", "љ"),
            ("NJ", "Њ"), ("Nj", "Њ"), ("nj", "њ"),
        ] {
            result = result.replacingOccurrences(of: latin, with: cyrillic)
        }
        let mapping: [Character: Character] = [
            "A":"А", "a":"а", "B":"Б", "b":"б", "C":"Ц", "c":"ц", "Č":"Ч", "č":"ч", "Ć":"Ћ", "ć":"ћ",
            "D":"Д", "d":"д", "Đ":"Ђ", "đ":"ђ", "E":"Е", "e":"е", "F":"Ф", "f":"ф", "G":"Г", "g":"г",
            "H":"Х", "h":"х", "I":"И", "i":"и", "J":"Ј", "j":"ј", "K":"К", "k":"к", "L":"Л", "l":"л",
            "M":"М", "m":"м", "N":"Н", "n":"н", "O":"О", "o":"о", "P":"П", "p":"п", "R":"Р", "r":"р",
            "S":"С", "s":"с", "Š":"Ш", "š":"ш", "T":"Т", "t":"т", "U":"У", "u":"у", "V":"В", "v":"в",
            "Z":"З", "z":"з", "Ž":"Ж", "ž":"ж",
        ]
        return String(result.map { mapping[$0] ?? $0 })
            .replacingOccurrences(of: "Wи-Фи", with: "Wi-Fi")
    }
}
