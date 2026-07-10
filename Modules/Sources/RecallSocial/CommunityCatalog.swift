import Foundation

/// Карточка стартовой колоды (вопрос/ответ). Полное содержимое лежит в приложении,
/// поэтому «Add to my decks» устанавливает настоящую колоду, а не оболочку.
public struct CommunityCard: Sendable, Hashable {
    public let front: String
    public let back: String
    public init(_ front: String, _ back: String) {
        self.front = front
        self.back = back
    }
}

/// Колода в библиотеке. Без выдуманных метрик: рейтинг приходит из SocialBackend
/// (локальные оценки пользователя), число изучающих появится только с сервером.
/// `curated == true` — колода собрана командой Recall, а не сообществом.
public struct CommunityDeck: Identifiable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let category: String
    public let symbol: String
    public let tintHex: UInt32
    public let summary: String
    /// Автор колоды (для кураторских — команда Recall).
    public let authorName: String
    public let curated: Bool
    /// Алгоритм по умолчанию для устанавливаемой колоды (id из SchedulerRegistry).
    public let schedulerType: String
    public let cards: [CommunityCard]

    public var cardCount: Int { cards.count }

    public init(id: String, title: String, category: String,
                symbol: String, tintHex: UInt32, summary: String,
                authorName: String = "Recall team", curated: Bool = true,
                schedulerType: String = "sm2", cards: [CommunityCard]) {
        self.id = id
        self.title = title
        self.category = category
        self.symbol = symbol
        self.tintHex = tintHex
        self.summary = summary
        self.authorName = authorName
        self.curated = curated
        self.schedulerType = schedulerType
        self.cards = cards
    }
}

/// Категория с цветом-акцентом для чипов.
public struct CommunityCategory: Identifiable, Sendable, Hashable {
    public let id: String          // совпадает с CommunityDeck.category
    public let title: String
    public let symbol: String
    public let tintHex: UInt32

    public init(id: String, title: String, symbol: String, tintHex: UInt32) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.tintHex = tintHex
    }
}

/// Шов каталога: UI получает провайдера через Environment и не зависит от
/// источника данных — сегодня это встроенные стартовые колоды, завтра сервер.
public protocol CatalogProviding: Sendable {
    var categories: [CommunityCategory] { get }
    /// Колоды в кураторском порядке (порядок витрины, без выдуманной «популярности»).
    var decks: [CommunityDeck] { get }
    func decks(in category: String) -> [CommunityDeck]
    func search(_ query: String) -> [CommunityDeck]
}

public extension CatalogProviding {
    func decks(in category: String) -> [CommunityDeck] {
        decks.filter { $0.category == category }
    }

    /// Поиск по названию, категории и описанию — «anatomy» находит и колоды,
    /// у которых слово встречается только в summary.
    func search(_ query: String) -> [CommunityDeck] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return decks.filter {
            $0.title.lowercased().contains(q)
                || $0.category.lowercased().contains(q)
                || $0.summary.lowercased().contains(q)
        }
    }
}

/// Встроенная витрина стартовых колод. Контент лежит локально (работает офлайн
/// и без аккаунтов); серверный каталог заменит только провайдера, не UI.
public struct BundledCatalog: CatalogProviding {
    public init() {}

    public var categories: [CommunityCategory] {
        [
            CommunityCategory(id: "Languages", title: "Languages", symbol: "character.bubble.fill", tintHex: 0xE8537A),
            CommunityCategory(id: "Geography", title: "Geography", symbol: "globe.europe.africa.fill", tintHex: 0x2ECC71),
            CommunityCategory(id: "Math", title: "Math", symbol: "function", tintHex: 0xB14CE0),
            CommunityCategory(id: "Anatomy", title: "Anatomy", symbol: "lungs.fill", tintHex: 0x3C7DFF),
            CommunityCategory(id: "Medicine", title: "Medicine", symbol: "cross.case.fill", tintHex: 0x1FA2A6),
            CommunityCategory(id: "Law", title: "Law", symbol: "scalemass", tintHex: 0x6C5CE7),
        ]
    }

    public var decks: [CommunityDeck] {
        [
            CommunityDeck(
                id: "spanish-essentials", title: "Spanish Essentials", category: "Languages",
                symbol: "character.bubble.fill", tintHex: 0xE8537A,
                summary: "The first words and phrases you need in Spanish: greetings, directions, food and everyday questions.",
                schedulerType: "language", cards: Content.spanishEssentials
            ),
            CommunityDeck(
                id: "english-irregular-verbs", title: "English Irregular Verbs", category: "Languages",
                symbol: "character.book.closed.fill", tintHex: 0xE8537A,
                summary: "The 40 most common irregular verbs with their past simple and past participle forms.",
                schedulerType: "language", cards: Content.irregularVerbs
            ),
            CommunityDeck(
                id: "world-capitals", title: "World Capitals", category: "Geography",
                symbol: "globe.europe.africa.fill", tintHex: 0x2ECC71,
                summary: "Capitals of 45 countries across every continent — a classic geography refresher.",
                cards: Content.worldCapitals
            ),
            CommunityDeck(
                id: "calculus-derivatives", title: "Calculus: Derivatives", category: "Math",
                symbol: "function", tintHex: 0xB14CE0,
                summary: "Every standard derivative and differentiation rule from a first calculus course.",
                schedulerType: "math", cards: Content.derivatives
            ),
            CommunityDeck(
                id: "anatomy-basics", title: "Human Anatomy Basics", category: "Anatomy",
                symbol: "lungs.fill", tintHex: 0x3C7DFF,
                summary: "Bones, organs and systems of the human body — the facts every anatomy course starts with.",
                cards: Content.anatomyBasics
            ),
            CommunityDeck(
                id: "medical-terminology", title: "Medical Terminology", category: "Medicine",
                symbol: "cross.case.fill", tintHex: 0x1FA2A6,
                summary: "Prefixes, suffixes and roots that unlock thousands of medical terms.",
                schedulerType: "medical", cards: Content.medicalTerminology
            ),
            CommunityDeck(
                id: "legal-latin", title: "Legal Latin & Maxims", category: "Law",
                symbol: "scalemass", tintHex: 0x6C5CE7,
                summary: "Latin terms and maxims every law student meets in the first year.",
                cards: Content.legalLatin
            ),
        ]
    }
}

// MARK: - Содержимое стартовых колод

private enum Content {
    static let spanishEssentials: [CommunityCard] = [
        .init("hello", "hola"),
        .init("goodbye", "adiós"),
        .init("please", "por favor"),
        .init("thank you", "gracias"),
        .init("yes / no", "sí / no"),
        .init("excuse me (to get attention)", "perdón / disculpe"),
        .init("I'm sorry", "lo siento"),
        .init("good morning", "buenos días"),
        .init("good afternoon", "buenas tardes"),
        .init("good night", "buenas noches"),
        .init("How are you?", "¿Cómo estás?"),
        .init("I'm fine, thanks", "Estoy bien, gracias"),
        .init("What's your name?", "¿Cómo te llamas?"),
        .init("My name is…", "Me llamo…"),
        .init("Nice to meet you", "Mucho gusto"),
        .init("Where is…?", "¿Dónde está…?"),
        .init("How much does it cost?", "¿Cuánto cuesta?"),
        .init("I don't understand", "No entiendo"),
        .init("Do you speak English?", "¿Hablas inglés?"),
        .init("Can you help me?", "¿Puedes ayudarme?"),
        .init("water", "el agua"),
        .init("food", "la comida"),
        .init("bread", "el pan"),
        .init("coffee", "el café"),
        .init("milk", "la leche"),
        .init("beer", "la cerveza"),
        .init("wine", "el vino"),
        .init("the bill, please", "la cuenta, por favor"),
        .init("house", "la casa"),
        .init("street", "la calle"),
        .init("city", "la ciudad"),
        .init("airport", "el aeropuerto"),
        .init("train station", "la estación de tren"),
        .init("hotel", "el hotel"),
        .init("room", "la habitación"),
        .init("bathroom", "el baño"),
        .init("left / right", "izquierda / derecha"),
        .init("straight ahead", "todo recto"),
        .init("today / tomorrow", "hoy / mañana"),
        .init("yesterday", "ayer"),
    ]

    static let irregularVerbs: [CommunityCard] = [
        .init("be", "was / were — been"),
        .init("become", "became — become"),
        .init("begin", "began — begun"),
        .init("break", "broke — broken"),
        .init("bring", "brought — brought"),
        .init("build", "built — built"),
        .init("buy", "bought — bought"),
        .init("catch", "caught — caught"),
        .init("choose", "chose — chosen"),
        .init("come", "came — come"),
        .init("do", "did — done"),
        .init("drink", "drank — drunk"),
        .init("drive", "drove — driven"),
        .init("eat", "ate — eaten"),
        .init("fall", "fell — fallen"),
        .init("feel", "felt — felt"),
        .init("find", "found — found"),
        .init("fly", "flew — flown"),
        .init("forget", "forgot — forgotten"),
        .init("get", "got — got / gotten"),
        .init("give", "gave — given"),
        .init("go", "went — gone"),
        .init("grow", "grew — grown"),
        .init("have", "had — had"),
        .init("know", "knew — known"),
        .init("leave", "left — left"),
        .init("lose", "lost — lost"),
        .init("make", "made — made"),
        .init("meet", "met — met"),
        .init("pay", "paid — paid"),
        .init("read", "read — read (pronounced “red”)"),
        .init("run", "ran — run"),
        .init("say", "said — said"),
        .init("see", "saw — seen"),
        .init("sing", "sang — sung"),
        .init("speak", "spoke — spoken"),
        .init("take", "took — taken"),
        .init("teach", "taught — taught"),
        .init("think", "thought — thought"),
        .init("write", "wrote — written"),
    ]

    static let worldCapitals: [CommunityCard] = [
        .init("France", "Paris"),
        .init("Germany", "Berlin"),
        .init("Italy", "Rome"),
        .init("Spain", "Madrid"),
        .init("Portugal", "Lisbon"),
        .init("United Kingdom", "London"),
        .init("Ireland", "Dublin"),
        .init("Netherlands", "Amsterdam"),
        .init("Belgium", "Brussels"),
        .init("Switzerland", "Bern"),
        .init("Austria", "Vienna"),
        .init("Poland", "Warsaw"),
        .init("Czechia", "Prague"),
        .init("Slovakia", "Bratislava"),
        .init("Hungary", "Budapest"),
        .init("Greece", "Athens"),
        .init("Türkiye", "Ankara"),
        .init("Russia", "Moscow"),
        .init("Ukraine", "Kyiv"),
        .init("Norway", "Oslo"),
        .init("Sweden", "Stockholm"),
        .init("Finland", "Helsinki"),
        .init("Denmark", "Copenhagen"),
        .init("Iceland", "Reykjavík"),
        .init("United States", "Washington, D.C."),
        .init("Canada", "Ottawa"),
        .init("Mexico", "Mexico City"),
        .init("Brazil", "Brasília"),
        .init("Argentina", "Buenos Aires"),
        .init("Chile", "Santiago"),
        .init("Peru", "Lima"),
        .init("Colombia", "Bogotá"),
        .init("China", "Beijing"),
        .init("Japan", "Tokyo"),
        .init("South Korea", "Seoul"),
        .init("India", "New Delhi"),
        .init("Thailand", "Bangkok"),
        .init("Vietnam", "Hanoi"),
        .init("Indonesia", "Jakarta"),
        .init("Australia", "Canberra"),
        .init("New Zealand", "Wellington"),
        .init("Egypt", "Cairo"),
        .init("South Africa (executive capital)", "Pretoria"),
        .init("Kenya", "Nairobi"),
        .init("Morocco", "Rabat"),
    ]

    static let derivatives: [CommunityCard] = [
        .init("d/dx xⁿ", "n·xⁿ⁻¹"),
        .init("d/dx c (constant)", "0"),
        .init("d/dx sin x", "cos x"),
        .init("d/dx cos x", "−sin x"),
        .init("d/dx tan x", "sec² x"),
        .init("d/dx cot x", "−csc² x"),
        .init("d/dx sec x", "sec x · tan x"),
        .init("d/dx csc x", "−csc x · cot x"),
        .init("d/dx eˣ", "eˣ"),
        .init("d/dx aˣ", "aˣ · ln a"),
        .init("d/dx ln x", "1/x"),
        .init("d/dx log_a x", "1 / (x · ln a)"),
        .init("d/dx √x", "1 / (2√x)"),
        .init("d/dx 1/x", "−1/x²"),
        .init("Product rule: (f·g)′", "f′·g + f·g′"),
        .init("Quotient rule: (f/g)′", "(f′·g − f·g′) / g²"),
        .init("Chain rule: (f(g(x)))′", "f′(g(x)) · g′(x)"),
        .init("d/dx arcsin x", "1 / √(1 − x²)"),
        .init("d/dx arccos x", "−1 / √(1 − x²)"),
        .init("d/dx arctan x", "1 / (1 + x²)"),
        .init("d/dx sinh x", "cosh x"),
        .init("d/dx cosh x", "sinh x"),
        .init("Definition of the derivative", "f′(x) = lim(h→0) [f(x+h) − f(x)] / h"),
        .init("d/dx x·ln x", "ln x + 1"),
        .init("d/dx f(x)·c (constant multiple)", "c · f′(x)"),
    ]

    static let anatomyBasics: [CommunityCard] = [
        .init("How many bones are in the adult human body?", "206"),
        .init("What is the largest organ of the human body?", "The skin"),
        .init("What is the largest bone?", "The femur (thigh bone)"),
        .init("What is the smallest bone?", "The stapes, in the middle ear"),
        .init("How many chambers does the heart have?", "Four: two atria and two ventricles"),
        .init("What do red blood cells carry, and with what protein?", "Oxygen, bound to hemoglobin"),
        .init("Where is insulin produced?", "In the beta cells of the pancreatic islets"),
        .init("Which organ produces bile?", "The liver"),
        .init("Where is bile stored?", "In the gallbladder"),
        .init("What is the largest artery?", "The aorta"),
        .init("What is the medical name for the windpipe?", "The trachea"),
        .init("Which muscle separates the chest from the abdomen?", "The diaphragm"),
        .init("Which gland is called the “master gland”?", "The pituitary gland"),
        .init("Which organs filter blood and produce urine?", "The kidneys"),
        .init("What connects muscle to bone?", "A tendon"),
        .init("What connects bone to bone?", "A ligament"),
        .init("What is the hardest substance in the body?", "Tooth enamel"),
        .init("How many ribs does a human have?", "24 (12 pairs)"),
        .init("What is the largest part of the brain?", "The cerebrum"),
        .init("Which part of the brain controls balance and coordination?", "The cerebellum"),
        .init("What is the heart muscle called?", "The myocardium"),
        .init("What is the medical name for the voice box?", "The larynx"),
        .init("What are the smallest blood vessels called?", "Capillaries"),
        .init("How many teeth does an adult normally have?", "32"),
        .init("What is the anatomical name of the kneecap?", "The patella"),
        .init("What is the anatomical name of the collarbone?", "The clavicle"),
        .init("What is the anatomical name of the shoulder blade?", "The scapula"),
        .init("Which bone is in the upper arm?", "The humerus"),
        .init("Which muscle group is at the front of the thigh?", "The quadriceps"),
        .init("What is the longest nerve in the body?", "The sciatic nerve"),
    ]

    static let medicalTerminology: [CommunityCard] = [
        .init("brady-", "slow (bradycardia — slow heart rate)"),
        .init("tachy-", "fast (tachycardia — fast heart rate)"),
        .init("-itis", "inflammation (gastritis, arthritis)"),
        .init("-ectomy", "surgical removal (appendectomy)"),
        .init("-otomy", "surgical incision (craniotomy)"),
        .init("-ostomy", "creating a surgical opening (colostomy)"),
        .init("hyper-", "above normal, excessive (hypertension)"),
        .init("hypo-", "below normal (hypoglycemia)"),
        .init("-emia", "blood condition (anemia)"),
        .init("hemo- / hemato-", "blood (hemorrhage, hematology)"),
        .init("cardio-", "heart (cardiology)"),
        .init("nephro- / ren-", "kidney (nephrology, renal)"),
        .init("hepato-", "liver (hepatitis)"),
        .init("gastro-", "stomach (gastroenterology)"),
        .init("neuro-", "nerve, nervous system (neurology)"),
        .init("osteo-", "bone (osteoporosis)"),
        .init("myo-", "muscle (myocardium)"),
        .init("derm- / cutane-", "skin (dermatology, subcutaneous)"),
        .init("-algia", "pain (neuralgia, myalgia)"),
        .init("-pathy", "disease (neuropathy)"),
        .init("-plasty", "surgical repair (rhinoplasty)"),
        .init("-scopy", "visual examination (endoscopy)"),
        .init("-megaly", "enlargement (hepatomegaly)"),
        .init("dys-", "difficult, painful, abnormal (dyspnea)"),
        .init("a- / an-", "absence of (apnea, anemia)"),
        .init("poly-", "many, much (polyuria)"),
        .init("oligo-", "few, scanty (oliguria)"),
        .init("-uria", "urine condition (hematuria)"),
        .init("leuko-", "white (leukocyte)"),
        .init("erythro-", "red (erythrocyte)"),
    ]

    static let legalLatin: [CommunityCard] = [
        .init("habeas corpus", "“Produce the body” — protection against unlawful detention"),
        .init("mens rea", "Guilty mind — the mental element of a crime"),
        .init("actus reus", "Guilty act — the physical element of a crime"),
        .init("pro bono", "Legal work done free of charge, for the public good"),
        .init("de facto", "In fact, in practice (regardless of what the law says)"),
        .init("de jure", "By law, in principle"),
        .init("prima facie", "At first sight; sufficient to establish a case unless rebutted"),
        .init("sub judice", "Under judicial consideration; not to be discussed publicly"),
        .init("ultra vires", "Beyond one's legal power or authority"),
        .init("inter alia", "Among other things"),
        .init("bona fide", "In good faith; genuine"),
        .init("caveat emptor", "Let the buyer beware"),
        .init("res judicata", "A matter already judged — cannot be re-litigated"),
        .init("in camera", "In private; hearing held in a closed courtroom"),
        .init("amicus curiae", "“Friend of the court” — a non-party who assists with expertise"),
        .init("ipso facto", "By the fact itself"),
        .init("obiter dictum", "A remark made in passing — persuasive but not binding"),
        .init("ratio decidendi", "The rationale for the decision — the binding part of a judgment"),
        .init("stare decisis", "“To stand by things decided” — the doctrine of precedent"),
        .init("ex parte", "On behalf of one side only, without the other party present"),
    ]
}
