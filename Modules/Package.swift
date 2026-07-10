// swift-tools-version: 6.0
import PackageDescription

// RecallKit — вся логика и UI приложения, нарезанные на изолированные модули.
// App-таргет (Xcode) тонкий: он зависит только от RecallAppFeature.
//
// Принцип модульности: зависимости объявлены явно. Модуль не может импортировать
// то, чего нет в его `dependencies`, — границы фич защищены компилятором.
// Доменные модули (Core, Scheduling, Importers) не зависят от SwiftUI/SwiftData,
// поэтому тестируются через `swift test` без симулятора.

let package = Package(
    name: "RecallKit",
    defaultLocalization: "en",
    // macOS добавлен только чтобы гонять доменные тесты на хосте через `swift test`.
    // Целевая платформа приложения — iOS; iOS-специфика спрятана за #if os(iOS).
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [
        .library(name: "RecallCore", targets: ["RecallCore"]),
        .library(name: "RecallPersistence", targets: ["RecallPersistence"]),
        .library(name: "RecallScheduling", targets: ["RecallScheduling"]),
        .library(name: "RecallImporters", targets: ["RecallImporters"]),
        .library(name: "RecallAI", targets: ["RecallAI"]),
        .library(name: "RecallSharing", targets: ["RecallSharing"]),
        .library(name: "RecallDesignSystem", targets: ["RecallDesignSystem"]),
        .library(name: "RecallServices", targets: ["RecallServices"]),
        .library(name: "RecallFeatureDecks", targets: ["RecallFeatureDecks"]),
        .library(name: "RecallFeatureCardEditor", targets: ["RecallFeatureCardEditor"]),
        .library(name: "RecallFeatureStudy", targets: ["RecallFeatureStudy"]),
        .library(name: "RecallFeatureLibrary", targets: ["RecallFeatureLibrary"]),
        .library(name: "RecallFeatureStats", targets: ["RecallFeatureStats"]),
        .library(name: "RecallFeatureSettings", targets: ["RecallFeatureSettings"]),
        .library(name: "RecallAppFeature", targets: ["RecallAppFeature"]),
    ],
    targets: [
        // MARK: Доменное ядро (чистый Swift, без UI/SwiftData)
        .target(name: "RecallCore"),

        // MARK: Хранение (SwiftData) — маппит @Model <-> доменные снимки
        .target(
            name: "RecallPersistence",
            dependencies: ["RecallCore", "RecallSharing"]
        ),

        // MARK: Шаринг колод (DTO .recalldeck + протокол бэкенда, без UI/SwiftData)
        .target(
            name: "RecallSharing",
            dependencies: ["RecallCore"]
        ),

        // MARK: Планировщики повторений (плагины за протоколом Scheduler)
        .target(
            name: "RecallScheduling",
            dependencies: ["RecallCore"]
        ),

        // MARK: Импортеры карточек (плагины за протоколом CardImporter)
        .target(
            name: "RecallImporters",
            dependencies: ["RecallCore"]
        ),

        // MARK: ИИ-сервисы (OpenRouter: генерация карточек + транскрипция, дедуп)
        .target(
            name: "RecallAI",
            dependencies: ["RecallCore"]
        ),

        // MARK: Дизайн-система (Liquid Glass компоненты, токены)
        .target(
            name: "RecallDesignSystem",
            dependencies: ["RecallCore"]
        ),

        // MARK: Сервисы (Haptics, Notifications, Sync/Account — заглушки на вырост)
        .target(
            name: "RecallServices",
            dependencies: ["RecallCore"]
        ),

        // MARK: Фичи
        .target(
            name: "RecallFeatureDecks",
            dependencies: [
                "RecallCore", "RecallPersistence", "RecallScheduling", "RecallDesignSystem", "RecallServices", "RecallSharing",
                "RecallFeatureStudy", "RecallFeatureCardEditor",  // деталка колоды открывает учёбу/редактор
            ]
        ),
        .target(
            name: "RecallFeatureCardEditor",
            dependencies: ["RecallCore", "RecallPersistence", "RecallImporters", "RecallAI", "RecallDesignSystem", "RecallServices", "RecallSharing"]
        ),
        .target(
            name: "RecallFeatureStudy",
            dependencies: [
                "RecallCore", "RecallPersistence", "RecallScheduling", "RecallDesignSystem", "RecallServices",
                "RecallFeatureCardEditor",  // контекстное меню карточки (Edit/Move) в сессии
            ]
        ),
        .target(
            name: "RecallFeatureLibrary",
            dependencies: ["RecallCore", "RecallPersistence", "RecallScheduling", "RecallDesignSystem", "RecallServices", "RecallSharing"]
        ),
        .target(
            name: "RecallFeatureStats",
            dependencies: ["RecallCore", "RecallPersistence", "RecallDesignSystem"]
        ),
        .target(
            name: "RecallFeatureSettings",
            // RecallAI: секция «AI» управляет личным ключом через AIConfiguration.
            dependencies: ["RecallCore", "RecallPersistence", "RecallDesignSystem", "RecallServices", "RecallAI"]
        ),

        // MARK: Композиция приложения (root view + сборка зависимостей)
        .target(
            name: "RecallAppFeature",
            dependencies: [
                "RecallCore", "RecallPersistence", "RecallScheduling", "RecallAI", "RecallDesignSystem", "RecallServices", "RecallSharing",
                "RecallFeatureDecks", "RecallFeatureCardEditor", "RecallFeatureStudy",
                "RecallFeatureLibrary", "RecallFeatureStats", "RecallFeatureSettings",
            ]
        ),

        // MARK: Тесты доменной логики (без симулятора)
        .testTarget(name: "RecallCoreTests", dependencies: ["RecallCore"]),
        .testTarget(name: "RecallSchedulingTests", dependencies: ["RecallScheduling", "RecallCore"]),
        .testTarget(name: "RecallImportersTests", dependencies: ["RecallImporters", "RecallCore"]),
        .testTarget(name: "RecallAITests", dependencies: ["RecallAI", "RecallCore"]),
        .testTarget(name: "RecallSharingTests", dependencies: ["RecallSharing", "RecallCore"]),
        .testTarget(name: "RecallPersistenceTests", dependencies: ["RecallPersistence", "RecallScheduling", "RecallCore"]),
        .testTarget(
            name: "RecallFeatureStudyTests",
            dependencies: ["RecallFeatureStudy", "RecallPersistence", "RecallScheduling", "RecallServices", "RecallCore"]
        ),
    ]
)
