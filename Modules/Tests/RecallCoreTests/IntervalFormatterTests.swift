import Testing
import Foundation
@testable import RecallCore

@Suite("IntervalFormatter")
struct IntervalFormatterTests {
    @Test("Секунды, минуты, часы, дни форматируются коротко")
    func basicUnits() {
        #expect(IntervalFormatter.short(60) == "1m")
        #expect(IntervalFormatter.short(8 * 60) == "8m")
        #expect(IntervalFormatter.short(15 * 60) == "15m")
        #expect(IntervalFormatter.short(2 * 3600) == "2h")
        #expect(IntervalFormatter.short(4 * 86_400) == "4d")
    }

    @Test("Месяцы и годы")
    func largeUnits() {
        #expect(IntervalFormatter.short(45 * 86_400) == "1.5mo")
        #expect(IntervalFormatter.short(400 * 86_400) == "1.1y")
    }

    @Test("Меньше секунды не уходит в 0")
    func subSecond() {
        #expect(IntervalFormatter.short(0) == "1s")
    }

    @Test("parseShort разбирает суффиксы единиц")
    func parseUnits() {
        #expect(IntervalFormatter.parseShort("90s") == 90)
        #expect(IntervalFormatter.parseShort("10m") == 600)
        #expect(IntervalFormatter.parseShort("2h") == 7_200)
        #expect(IntervalFormatter.parseShort("4d") == 345_600)
        #expect(IntervalFormatter.parseShort("1mo") == 2_592_000)
        #expect(IntervalFormatter.parseShort("1y") == 31_536_000)
    }

    @Test("parseShort: голое число — минуты, запятая — десятичный разделитель")
    func parseBareAndDecimal() {
        #expect(IntervalFormatter.parseShort("15") == 900)
        #expect(IntervalFormatter.parseShort("1.5h") == 5_400)
        #expect(IntervalFormatter.parseShort("1,5h") == 5_400)
        #expect(IntervalFormatter.parseShort(" 10m ") == 600)
    }

    @Test("parseShort: мусор и отрицательные не разбираются")
    func parseInvalid() {
        #expect(IntervalFormatter.parseShort("") == nil)
        #expect(IntervalFormatter.parseShort("abc") == nil)
        #expect(IntervalFormatter.parseShort("-5m") == nil)
        #expect(IntervalFormatter.parseShort("m") == nil)
    }
}

@Suite("SchedulerConfig")
struct SchedulerConfigTests {
    @Test("default-доступ к скалярам и спискам")
    func defaults() {
        let cfg = SchedulerConfig(values: ["a": 2], intervals: ["s": [1, 2, 3]])
        #expect(cfg.double("a", default: 0) == 2)
        #expect(cfg.double("missing", default: 9) == 9)
        #expect(cfg.list("s", default: []) == [1, 2, 3])
        #expect(cfg.list("missing", default: [7]) == [7])
    }

    @Test("Codable round-trip сохраняет значения")
    func codableRoundTrip() throws {
        let cfg = SchedulerConfig(values: ["ease": 2.5], intervals: ["steps": [60, 900]])
        let data = try JSONEncoder().encode(cfg)
        let decoded = try JSONDecoder().decode(SchedulerConfig.self, from: data)
        #expect(decoded == cfg)
    }
}
