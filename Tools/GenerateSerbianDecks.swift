import Foundation

struct ArtifactCard: Codable {
    let fields: [String: String]
    let tags: [String]
    let reverse: Bool
}

struct ArtifactDeck: Codable {
    let formatVersion: Int
    let name: String
    let summary: String
    let authorName: String
    let noteTypeID: String
    let schedulerType: String
    let newCardsPerDayLimit: Int
    let reviewsPerDayLimit: Int
    let cards: [ArtifactCard]
    let exportedAt: Date
}

struct DeckSpec {
    let fileName: String
    let name: String
    let summary: String
    let dailyLimit: Int
    let expectedCount: Int
    let rows: String
}

let survival = DeckSpec(
    fileName: "Serbian-01-Survival.recalldeck",
    name: "Сербский 01 — Поездка и бытовые ситуации",
    summary: "90 двусторонних фраз для вежливости, кафе, магазинов, транспорта, жилья и экстренных ситуаций. RU + EN → сербская кириллица + Latinica + озвучка.",
    dailyLimit: 10,
    expectedCount: 90,
    rows: """
politeness|Привет! (неформально)|Hi!|Ćao!|С друзьями, ровесниками и в неформальной обстановке.
politeness|Доброе утро!|Good morning!|Dobro jutro!|Обычно до позднего утра.
politeness|Добрый день!|Good afternoon!|Dobar dan!|Безопасное нейтральное приветствие почти везде.
politeness|Добрый вечер!|Good evening!|Dobro veče!|При встрече вечером.
politeness|До свидания!|Goodbye!|Doviđenja!|Нейтральное и вежливое прощание.
politeness|Пожалуйста.|Please.|Molim.|Просьба или ответ, когда передаёте что-то.
politeness|Спасибо.|Thank you.|Hvala.|Универсально.
politeness|Большое спасибо.|Thank you very much.|Hvala puno.|Тёплая благодарность без излишней формальности.
politeness|Не за что.|You're welcome.|Nema na čemu.|Ответ на благодарность.
politeness|Извините. (вежливо)|Excuse me. / Sorry.|Izvinite.|К незнакомому человеку или нескольким людям.
politeness|Извини. (неформально)|Sorry.|Izvini.|К одному человеку на «ты».
politeness|Без проблем.|No problem.|Nema problema.|Неформально и дружелюбно.
repair|Я плохо говорю по-сербски.|I don't speak Serbian well.|Ne govorim dobro srpski.|Честно обозначить уровень языка.
repair|Вы говорите по-английски?|Do you speak English?|Da li govorite engleski?|Вежливая форма к незнакомому человеку.
repair|Вы говорите по-русски?|Do you speak Russian?|Da li govorite ruski?|Вежливая форма к незнакомому человеку.
repair|Я не понимаю.|I don't understand.|Ne razumem.|Коротко и естественно.
repair|Я понимаю.|I understand.|Razumem.|Подтверждение понимания.
repair|Повторите, пожалуйста.|Could you repeat that?|Možete li da ponovite?|Вежливая просьба.
repair|Говорите, пожалуйста, медленнее.|Could you speak more slowly?|Možete li da govorite sporije?|Если речь слишком быстрая.
repair|Как это сказать по-сербски?|How do you say this in Serbian?|Kako se ovo kaže na srpskom?|Показать на предмет или фразу.
repair|Что означает это слово?|What does this word mean?|Šta znači ova reč?|Для уточнения значения.
repair|Можете мне это написать?|Could you write it down for me?|Možete li da mi to napišete?|Полезно для адреса, цены или имени.
money-time|Сколько это стоит?|How much does this cost?|Koliko ovo košta?|Универсальный вопрос о цене.
money-time|Можно заплатить картой?|Can I pay by card?|Da li mogu da platim karticom?|В магазине, кафе или такси.
money-time|Можно заплатить наличными?|Can I pay in cash?|Da li mogu da platim gotovinom?|Когда способ оплаты неясен.
money-time|У вас есть сдача?|Do you have change?|Imate li sitno?|Когда платите крупной купюрой.
money-time|Мне нужен чек.|I need a receipt.|Treba mi račun.|В магазине; в ресторане эта же фраза значит «счёт».
money-time|Который час?|What time is it?|Koliko je sati?|Нейтральный вопрос о времени.
money-time|Во сколько вы открываетесь?|What time do you open?|U koliko sati otvarate?|К магазину, кафе или сервису.
money-time|Во сколько вы закрываетесь?|What time do you close?|U koliko sati zatvarate?|К магазину, кафе или сервису.
money-time|Мне нужно это сегодня.|I need this today.|Treba mi ovo danas.|Срок выполнения или покупки.
money-time|Мне нужно это завтра.|I need this tomorrow.|Treba mi ovo sutra.|Срок выполнения или покупки.
money-time|Мне нужно это сейчас.|I need this now.|Treba mi ovo sada.|Только когда действительно срочно.
money-time|Подождите пять минут, пожалуйста.|Please wait five minutes.|Sačekajte pet minuta, molim.|Вежливая форма к незнакомому человеку.
money-time|Увидимся завтра.|See you tomorrow.|Vidimo se sutra.|Неформальное прощание.
cafe|Столик на одного, пожалуйста.|A table for one, please.|Sto za jednu osobu, molim.|В ресторане или кафе.
cafe|У вас есть свободный столик?|Do you have a free table?|Imate li slobodan sto?|При входе в кафе или ресторан.
cafe|Можно меню, пожалуйста?|Could I have the menu, please?|Mogu li da dobijem jelovnik, molim?|Нейтральная вежливая просьба.
cafe|Что вы рекомендуете?|What do you recommend?|Šta preporučujete?|К официанту или продавцу.
cafe|Я бы хотел кофе.|I would like a coffee.|Želeo bih kafu.|Форма от мужчины; женщина говорит «Želela bih».
cafe|Один кофе, пожалуйста.|One coffee, please.|Jednu kafu, molim.|Короткий естественный заказ.
cafe|Одно пиво, пожалуйста.|One beer, please.|Jedno pivo, molim.|Короткий естественный заказ.
cafe|Стакан воды, пожалуйста.|A glass of water, please.|Čašu vode, molim.|Обычная вода; газированную уточняют отдельно.
cafe|Без сахара, пожалуйста.|Without sugar, please.|Bez šećera, molim.|К напитку или блюду.
cafe|Без льда, пожалуйста.|No ice, please.|Bez leda, molim.|К напитку.
cafe|Это острое?|Is this spicy?|Da li je ovo ljuto?|О еде.
cafe|Я не ем мясо.|I don't eat meat.|Ne jedem meso.|Не означает автоматически «веган».
cafe|У меня аллергия на орехи.|I'm allergic to nuts.|Alergičan sam na orašaste plodove.|Форма от мужчины; женщина говорит «Alergična sam».
cafe|Счёт, пожалуйста.|The bill, please.|Račun, molim.|Стандартная просьба в кафе или ресторане.
cafe|Обслуживание включено?|Is service included?|Da li je usluga uključena?|Уточнение перед чаевыми.
shop|Я ищу это.|I'm looking for this.|Tražim ovo.|Можно показать фото или предмет.
shop|У вас есть другой размер?|Do you have another size?|Imate li drugu veličinu?|Одежда или обувь.
shop|Можно примерить?|Can I try it on?|Mogu li da probam?|В магазине одежды.
shop|Где примерочная?|Where is the fitting room?|Gde je kabina za presvlačenje?|В магазине одежды.
shop|Это мне мало.|This is too small for me.|Ovo mi je malo.|Об одежде или обуви.
shop|Это мне велико.|This is too big for me.|Ovo mi je veliko.|Об одежде или обуви.
shop|Я возьму это.|I'll take this.|Uzeću ovo.|Когда решили купить.
shop|Я только смотрю.|I'm just looking.|Samo gledam.|Вежливый ответ продавцу.
shop|У вас есть пакет?|Do you have a bag?|Imate li kesu?|На кассе.
shop|Можно это вернуть?|Can I return this?|Mogu li da vratim ovo?|Возврат покупки.
shop|Мне нужна SIM-карта.|I need a SIM card.|Treba mi SIM kartica.|В салоне связи или киоске.
shop|Можете мне помочь?|Can you help me?|Možete li da mi pomognete?|Универсальная вежливая просьба.
transport|Где находится центр?|Where is the city center?|Gde je centar?|Базовый вопрос о направлении.
transport|Как добраться до вокзала?|How do I get to the station?|Kako da stignem do stanice?|«Stanica» уточняется контекстом: автобусная или железнодорожная.
transport|Это далеко?|Is it far?|Da li je daleko?|После вопроса о месте.
transport|Можно дойти пешком?|Can I walk there?|Da li mogu peške?|Уточнение расстояния.
transport|Налево.|To the left.|Levo.|Понимать или давать направление.
transport|Направо.|To the right.|Desno.|Понимать или давать направление.
transport|Прямо.|Straight ahead.|Pravo.|Понимать или давать направление.
transport|На следующем углу.|At the next corner.|Na sledećem uglu.|Ориентир в маршруте.
transport|Какой автобус идёт в центр?|Which bus goes to the center?|Koji autobus ide do centra?|Вопрос о маршруте.
transport|Где автобусная остановка?|Where is the bus stop?|Gde je autobuska stanica?|Для городского транспорта.
transport|Один билет до Нови-Сада, пожалуйста.|One ticket to Novi Sad, please.|Jednu kartu do Novog Sada, molim.|Название города меняет форму после «do».
transport|Этот автобус идёт до центра?|Does this bus go to the center?|Da li ovaj autobus ide do centra?|Перед посадкой.
transport|Где мне выходить?|Where should I get off?|Gde treba da izađem?|Попросить подсказать остановку.
transport|Вызовите мне такси, пожалуйста.|Please call me a taxi.|Pozovite mi taksi, molim.|В отеле или ресторане.
stay|У меня бронь на имя Артём.|I have a reservation under the name Artem.|Imam rezervaciju na ime Artjom.|Замените имя при необходимости.
stay|Можно заселиться?|Can I check in?|Da li mogu da se prijavim?|В отеле или апартаментах.
stay|Во сколько выезд?|What time is check-out?|U koliko sati je odjava?|Уточнить правила проживания.
stay|Какой пароль от Wi-Fi?|What is the Wi-Fi password?|Koja je lozinka za Wi-Fi?|В жилье, кафе или офисе.
stay|Кондиционер не работает.|The air conditioning isn't working.|Klima ne radi.|Сообщить хозяину или на ресепшен.
stay|Нет горячей воды.|There is no hot water.|Nema tople vode.|Сообщить о проблеме.
stay|Можете кого-нибудь прислать?|Could you send someone?|Možete li da pošaljete nekoga?|Чтобы устранить проблему в номере.
safety|Мне нужен врач.|I need a doctor.|Treba mi lekar.|При проблеме со здоровьем.
safety|У меня болит живот.|My stomach hurts.|Boli me stomak.|Можно заменить часть тела.
safety|Мне плохо.|I feel sick.|Loše mi je.|Общее плохое самочувствие.
safety|У меня аллергия на пенициллин.|I'm allergic to penicillin.|Alergičan sam na penicilin.|Форма от мужчины; женщина говорит «Alergična sam».
safety|Вызовите скорую помощь!|Call an ambulance!|Pozovite hitnu pomoć!|Экстренная ситуация.
safety|Я потерял паспорт.|I lost my passport.|Izgubio sam pasoš.|Форма от мужчины; женщина говорит «Izgubila sam».
safety|Позовите полицию!|Call the police!|Pozovite policiju!|Только при реальной угрозе или происшествии.
"""
)

let social = DeckSpec(
    fileName: "Serbian-02-Social.recalldeck",
    name: "Сербский 02 — Знакомства и small talk",
    summary: "45 двусторонних разговорных фраз для знакомства, рассказа о себе, интересов, реакций, планов и обмена контактами. RU + EN → Serbian.",
    dailyLimit: 6,
    expectedCount: 45,
    rows: """
intro|Как тебя зовут?|What's your name?|Kako se zoveš?|К одному человеку на «ты».
intro|Меня зовут Артём.|My name is Artem.|Zovem se Artjom.|Замените имя при необходимости.
intro|Очень приятно.|Nice to meet you.|Drago mi je.|Стандартная реакция при знакомстве.
intro|Откуда ты?|Where are you from?|Odakle si?|Неформально.
intro|Я из России.|I'm from Russia.|Ja sam iz Rusije.|Нейтральный ответ.
intro|Ты из Белграда?|Are you from Belgrade?|Da li si iz Beograda?|Неформально.
intro|Я недавно в Сербии.|I'm new to Serbia.|Nedavno sam došao u Srbiju.|Форма от мужчины; женщина говорит «došla».
intro|Я учу сербский.|I'm learning Serbian.|Učim srpski.|Хороший мост к дальнейшему разговору.
intro|Я пока немного говорю.|I only speak a little so far.|Za sada govorim samo malo.|Честно обозначить уровень.
intro|Рад познакомиться с тобой.|I'm glad to meet you.|Drago mi je što smo se upoznali.|Тёплая завершающая фраза знакомства.
life|Где ты живёшь?|Where do you live?|Gde živiš?|Неформально.
life|Я живу в Белграде.|I live in Belgrade.|Živim u Beogradu.|После «u» город стоит в местном падеже.
life|Как давно ты здесь живёшь?|How long have you lived here?|Koliko dugo živiš ovde?|Неформальный small talk.
life|Чем ты занимаешься?|What do you do?|Čime se baviš?|О работе или основной деятельности.
life|Я работаю над своим проектом.|I'm working on my own project.|Radim na svom projektu.|Нейтральный рассказ о себе.
life|Я работаю удалённо.|I work remotely.|Radim na daljinu.|О формате работы.
life|Тебе нравится Белград?|Do you like Belgrade?|Da li ti se sviđa Beograd?|Неформально.
life|Как тебе Сербия?|How do you like Serbia?|Kako ti se sviđa Srbija?|Частый дружелюбный вопрос.
life|Ты часто бываешь здесь?|Do you come here often?|Da li često dolaziš ovde?|О месте, кафе или районе; без пикап-интонации.
life|Как прошёл твой день?|How was your day?|Kako ti je prošao dan?|Неформально и заботливо.
interests|Что ты любишь делать в свободное время?|What do you like doing in your free time?|Šta voliš da radiš u slobodno vreme?|Открытый вопрос.
interests|Какая музыка тебе нравится?|What kind of music do you like?|Kakvu muziku voliš?|Неформально.
interests|Какие фильмы ты любишь?|What kind of movies do you like?|Kakve filmove voliš?|Неформально.
interests|У тебя есть хобби?|Do you have any hobbies?|Imaš li neki hobi?|Неформально.
interests|Я люблю путешествовать.|I like traveling.|Volim da putujem.|Рассказ о себе.
interests|Я люблю живую музыку.|I like live music.|Volim muziku uživo.|Рассказ о себе.
interests|Я люблю пробовать новые места.|I like trying new places.|Volim da otkrivam nova mesta.|Естественнее буквального «пробовать места».
interests|Какое твоё любимое место в Белграде?|What's your favorite place in Belgrade?|Koje je tvoje omiljeno mesto u Beogradu?|Просьба о личной рекомендации.
interests|Что посоветуешь посмотреть?|What would you recommend seeing?|Šta preporučuješ da vidim?|Неформально.
interests|Расскажи мне об этом.|Tell me about it.|Pričaj mi o tome.|Показывает интерес к собеседнику.
reaction|Правда?|Really?|Stvarno?|Удивление или интерес.
reaction|Серьёзно?|Seriously?|Ozbiljno?|Сильнее, чем «Stvarno?».
reaction|Классно!|Great!|Super!|Очень частая положительная реакция.
reaction|Очень интересно.|That's very interesting.|Baš zanimljivo.|Поддержать разговор.
reaction|Я понимаю.|I understand.|Razumem.|Нейтральное подтверждение.
reaction|Я тоже.|Me too.|I ja.|Согласие с опытом или предпочтением.
reaction|Возможно.|Maybe.|Možda.|Мягкий неопределённый ответ.
reaction|Зависит от ситуации.|It depends.|Zavisi od situacije.|Когда нет простого ответа.
plans|Что ты делаешь на выходных?|What are you doing this weekend?|Šta radiš za vikend?|Неформально.
plans|Хочешь выпить кофе?|Would you like to get coffee?|Hoćeš na kafu?|Естественное неформальное приглашение.
plans|Ты свободна завтра?|Are you free tomorrow?|Da li si slobodna sutra?|К девушке; к мужчине «slobodan».
plans|Можем списаться позже.|We can text later.|Možemo da se čujemo kasnije.|Буквально шире: созвониться или списаться.
plans|Как тебя найти в Instagram?|How can I find you on Instagram?|Kako da te nađem na Instagramu?|Неформальный обмен контактами.
plans|Вот мой номер.|Here's my number.|Evo mog broja.|Передать контакт.
plans|Увидимся позже.|See you later.|Vidimo se kasnije.|Дружелюбное прощание.
"""
)

let dating = DeckSpec(
    fileName: "Serbian-03-Dating.recalldeck",
    name: "Сербский 03 — Dating и nightlife",
    summary: "30 двусторонних уважительных фраз для знакомства с девушкой, флирта, танца, приглашения, согласия, границ, контактов и красивого завершения разговора.",
    dailyLimit: 4,
    expectedCount: 30,
    rows: """
approach|Привет, можно к тебе присоединиться?|Hi, may I join you?|Ćao, mogu li da ti se pridružim?|Нейтральный уважительный подход.
approach|Это место свободно?|Is this seat free?|Da li je ovo mesto slobodno?|Начать разговор без давления.
approach|Как проходит твой вечер?|How is your evening going?|Kako ti protiče veče?|Открытый вопрос в баре или на мероприятии.
approach|Ты здесь с друзьями?|Are you here with friends?|Jesi li ovde sa prijateljima?|Неформально; не отделяйте человека от компании без согласия.
approach|Можно угостить тебя напитком?|Can I buy you a drink?|Mogu li da te častim pićem?|Предложение, а не ожидание согласия.
approach|Ты не против, если я сяду здесь?|Do you mind if I sit here?|Da li ti smeta ako sednem ovde?|Уважительная проверка комфорта.
compliment|Ты очень милая.|You're really lovely.|Baš si simpatična.|Тёплый и относительно лёгкий комплимент девушке.
compliment|У тебя красивая улыбка.|You have a beautiful smile.|Imaš lep osmeh.|Прямой, но нейтральный комплимент.
compliment|Мне нравится твой стиль.|I like your style.|Sviđa mi se tvoj stil.|Одежда и общий образ.
compliment|Ты сегодня прекрасно выглядишь.|You look great tonight.|Baš lepo izgledaš večeras.|Уместно, когда контакт уже установлен.
compliment|Мне приятно с тобой разговаривать.|I enjoy talking with you.|Prijatno mi je da pričam s tobom.|Комплимент общению, а не внешности.
conversation|Что ты обычно делаешь для развлечения?|What do you usually do for fun?|Šta obično radiš za zabavu?|Открытый вопрос.
conversation|Какое твоё любимое место для выхода?|What's your favorite place to go out?|Koje je tvoje omiljeno mesto za izlazak?|О барах, клубах и мероприятиях.
conversation|Какую музыку ты любишь?|What music do you like?|Kakvu muziku voliš?|Лёгкая тема в клубе или баре.
conversation|Хочешь потанцевать?|Would you like to dance?|Hoćeš da plešemo?|Прямое приглашение без давления.
conversation|Хочешь ещё один напиток?|Would you like another drink?|Želiš li još jedno piće?|Сначала дождитесь ясного ответа.
conversation|Давай перейдём туда, где потише?|Shall we go somewhere quieter?|Hoćemo li negde gde je tiše?|Только как предложение; не настаивать.
consent|Тебе это приятно?|Does this feel good to you?|Da li ti ovo prija?|Прямая проверка комфорта.
consent|Можно тебя поцеловать?|May I kiss you?|Mogu li da te poljubim?|Прямой запрос согласия.
consent|Если не хочешь — без проблем.|If you don't want to, no problem.|Ako ne želiš, nema problema.|Снять давление и принять любой ответ.
consent|Я не хочу тебе мешать.|I don't want to bother you.|Ne želim da ti smetam.|Вежливо дать пространство.
consent|Скажи, если хочешь, чтобы я остановился.|Tell me if you want me to stop.|Reci mi ako želiš da stanem.|Форма от мужчины; уважение к границам.
consent|Я понимаю, всё в порядке.|I understand, it's okay.|Razumem, sve je u redu.|Спокойно принять отказ или границу.
contact|Хочешь подписаться друг на друга в Instagram?|Would you like to follow each other on Instagram?|Hoćeš da se zapratimo na Instagramu?|Лёгкий и естественный способ остаться на связи.
contact|Я хотел бы увидеть тебя снова.|I'd like to see you again.|Voleo bih da te vidim ponovo.|Форма от мужчины; женщина говорит «Volela bih».
contact|Ты свободна на этой неделе?|Are you free this week?|Da li si slobodna ove nedelje?|К девушке.
contact|Можно написать тебе завтра?|May I text you tomorrow?|Mogu li da ti pišem sutra?|Уточнить комфортный следующий контакт.
exit|Мне было очень приятно.|I had a really nice time.|Bilo mi je baš lepo.|Тёплое завершение встречи.
exit|Мне пора идти, но я хотел бы остаться на связи.|I have to go, but I'd like to stay in touch.|Moram da idem, ali voleo bih da ostanemo u kontaktu.|Форма от мужчины.
exit|Хорошего продолжения вечера.|Enjoy the rest of your evening.|Uživaj u ostatku večeri.|Дружелюбное прощание без давления.
"""
)

let specs = [survival, social, dating]
let outputURL = URL(
    fileURLWithPath: CommandLine.arguments.dropFirst().first
        ?? "Modules/Sources/RecallSocial/Resources/SerbianDecks"
)
try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
encoder.dateEncodingStrategy = .iso8601

for spec in specs {
    let rows = spec.rows.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    guard rows.count == spec.expectedCount else {
        throw NSError(domain: "DeckBuilder", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(spec.fileName): expected \(spec.expectedCount) rows, found \(rows.count)"])
    }
    var seenLatin = Set<String>()
    var seenRussian = Set<String>()
    let cards = try rows.enumerated().map { offset, row -> ArtifactCard in
        let columns = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard columns.count == 5 else {
            throw NSError(domain: "DeckBuilder", code: 2, userInfo: [NSLocalizedDescriptionKey: "\(spec.fileName) row \(offset + 1): expected 5 columns, found \(columns.count)"])
        }
        let section = columns[0]
        let cueRU = columns[1]
        let cueEN = columns[2]
        let latin = columns[3]
        let usage = columns[4]
        guard !cueRU.isEmpty, !cueEN.isEmpty, !latin.isEmpty, !usage.isEmpty else {
            throw NSError(domain: "DeckBuilder", code: 3, userInfo: [NSLocalizedDescriptionKey: "\(spec.fileName) row \(offset + 1): empty required content"])
        }
        guard seenLatin.insert(latin.lowercased()).inserted else {
            throw NSError(domain: "DeckBuilder", code: 4, userInfo: [NSLocalizedDescriptionKey: "\(spec.fileName): duplicate Serbian phrase \(latin)"])
        }
        guard seenRussian.insert(cueRU.lowercased()).inserted else {
            throw NSError(domain: "DeckBuilder", code: 5, userInfo: [NSLocalizedDescriptionKey: "\(spec.fileName): duplicate Russian cue \(cueRU)"])
        }
        return ArtifactCard(
            fields: [
                "cueRU": cueRU,
                "cueEN": cueEN,
                "serbianCyrillic": serbianCyrillic(from: latin),
                "serbianLatin": latin,
                "pronunciation": "≈ " + russianReadingHint(from: latin),
                "usage": usage,
            ],
            tags: ["serbian", "travel", section, "level:A1-A2"],
            reverse: true
        )
    }
    let deck = ArtifactDeck(
        formatVersion: 2,
        name: spec.name,
        summary: spec.summary,
        authorName: "Recall — curated Serbian travel set",
        noteTypeID: "language.serbian.travel",
        schedulerType: "language",
        newCardsPerDayLimit: spec.dailyLimit,
        reviewsPerDayLimit: 0,
        cards: cards,
        exportedAt: Date(timeIntervalSince1970: 1_783_888_800)
    )
    try encoder.encode(deck).write(to: outputURL.appendingPathComponent(spec.fileName), options: .atomic)
}

func serbianCyrillic(from text: String) -> String {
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

func russianReadingHint(from text: String) -> String {
    var result = text.lowercased()
    for (latin, russian) in [("dž", "дж"), ("lj", "ль"), ("nj", "нь")] {
        result = result.replacingOccurrences(of: latin, with: russian)
    }
    let mapping: [Character: String] = [
        "a":"а", "b":"б", "c":"ц", "č":"ч", "ć":"ч", "d":"д", "đ":"дж", "e":"э", "f":"ф", "g":"г",
        "h":"х", "i":"и", "j":"й", "k":"к", "l":"л", "m":"м", "n":"н", "o":"о", "p":"п", "r":"р",
        "s":"с", "š":"ш", "t":"т", "u":"у", "v":"в", "z":"з", "ž":"ж",
    ]
    return result.map { mapping[$0] ?? String($0) }.joined()
        .replacingOccurrences(of: "wи-фи", with: "вай-фай")
}
