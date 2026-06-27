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
