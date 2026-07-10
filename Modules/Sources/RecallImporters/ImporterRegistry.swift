import Foundation
import RecallCore

/// Реестр источников импорта (по аналогии со SchedulerRegistry).
public final class ImporterRegistry: @unchecked Sendable {
    public static let shared = ImporterRegistry()

    private let lock = NSLock()
    private var storage: [ImporterIdentifier: any CardImporter] = [:]
    private var order: [ImporterIdentifier] = []

    public init() {}

    public func register(_ importer: any CardImporter) {
        lock.lock(); defer { lock.unlock() }
        if storage[importer.identifier] == nil { order.append(importer.identifier) }
        storage[importer.identifier] = importer
    }

    public func importer(for id: ImporterIdentifier) -> (any CardImporter)? {
        lock.lock(); defer { lock.unlock() }
        return storage[id]
    }

    public var all: [any CardImporter] {
        lock.lock(); defer { lock.unlock() }
        return order.compactMap { storage[$0] }
    }
}

/// Регистрация встроенных текстовых импортеров (Paste и CSV; Quizlet-экспорт
/// идёт через Paste). Anki .apkg — бинарный путь (`AnkiPackage`: ZIP + SQLite),
/// в текстовый реестр плагинов не входит: у него свой вход (Data) и свой UI.
public enum Importers {
    public static func registerBuiltins(into registry: ImporterRegistry = .shared) {
        registry.register(PasteImporter())
        registry.register(CSVImporter())
    }
}
