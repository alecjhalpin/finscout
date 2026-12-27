import Foundation
import Testing
@testable import FinScoutCore

@Suite struct CalendarDateTests {
    @Test func parsing() {
        #expect(CalendarDate("2024-02-29") != nil)
        #expect(CalendarDate("2026-02-29") == nil)
        #expect(CalendarDate("2026-2-9") == nil)
        #expect(CalendarDate("1900-02-29") == nil)
        #expect(CalendarDate("2000-02-29")?.description == "2000-02-29")
    }

    @Test func localDayDependsOnTimeZone() {
        // 03:30 UTC on 1 March is still 28 February in Georgia.
        let instant = ISO8601DateFormatter().date(from: "2027-03-01T03:30:00Z")!
        #expect(CalendarDate(instant, in: TimeZone(identifier: "America/New_York")!).description == "2027-02-28")
        #expect(CalendarDate(instant, in: TimeZone(identifier: "UTC")!).description == "2027-03-01")
    }

    @Test func seasonEdgesAreInclusive() {
        let p = SeasonPeriod(start: SeasonDay("--03-15")!, end: SeasonDay("--05-15")!)
        #expect(p.contains(CalendarDate("2026-03-14")!) == false)
        #expect(p.contains(CalendarDate("2026-03-15")!) == true)
        #expect(p.contains(CalendarDate("2026-05-15")!) == true)
        #expect(p.contains(CalendarDate("2026-05-16")!) == false)
    }

    @Test func seasonWrapsYearEndAndHandlesLeapDay() {
        let p = SeasonPeriod(start: SeasonDay("--11-01")!, end: SeasonDay("--02-29")!)
        #expect(p.contains(CalendarDate("2026-12-31")!) == true)
        #expect(p.contains(CalendarDate("2027-02-28")!) == true)
        #expect(p.contains(CalendarDate("2028-02-29")!) == true)
        #expect(p.contains(CalendarDate("2028-03-01")!) == false)
        #expect(SeasonDay("--02-30") == nil)
    }

    @Test func mixedOrBackwardsPeriodsAreUnknown() {
        let mixed = SeasonPeriod(start: SeasonDay("2026-03-15")!, end: SeasonDay("--05-15")!)
        #expect(mixed.contains(CalendarDate("2026-04-01")!) == nil)
        let backwards = SeasonPeriod(start: SeasonDay("2026-05-15")!, end: SeasonDay("2026-03-15")!)
        #expect(backwards.contains(CalendarDate("2026-04-01")!) == nil)
    }
}

@Suite struct MeasurementTests {
    @Test func strictDecimalParsing() {
        #expect(ExactDecimal("15.5")?.description == "15.5")
        for bad in ["", ".", "1.", ".5", "1,5", "1e3", "12 in", "1.2.3", "-"] { #expect(ExactDecimal(bad) == nil, "\(bad)") }
    }

    @Test func conversionsAreExact() {
        let cm = LengthReading(value: ExactDecimal("30.48")!, unit: .centimeters, method: .total, source: .physical)
        let inches = LengthReading(value: ExactDecimal("12")!, unit: .inches, method: .total, source: .physical)
        let feet = LengthReading(value: ExactDecimal("1")!, unit: .feet, method: .total, source: .physical)
        #expect(cm.millimeters == inches.millimeters)
        #expect(cm.millimeters == feet.millimeters)
        let lb = WeightReading(value: ExactDecimal("1")!, unit: .pounds, source: .physical)
        let oz = WeightReading(value: ExactDecimal("16")!, unit: .ounces, source: .physical)
        #expect(lb.grams == oz.grams)
    }

    @Test func rangeEdges() {
        let atLeast12 = SizeRange(min: ExactDecimal("12"), minInclusive: true)
        let over12 = SizeRange(min: ExactDecimal("12"), minInclusive: false)
        let f = LengthUnit.inches.millimeters
        #expect(atLeast12.contains(12 * f, factor: f))
        #expect(!over12.contains(12 * f, factor: f))
        #expect(!atLeast12.contains(Decimal(string: "11.999999")! * f, factor: f))
    }

    @Test func protectedSlotWithUncertainty() {
        // May keep up to 12 and from 15 up; 12 < x < 15 is protected.
        let ranges = [SizeRange(max: ExactDecimal("12"), maxInclusive: true), SizeRange(min: ExactDecimal("15"), minInclusive: true)]
        let f = LengthUnit.inches.millimeters
        func test(_ v: String, _ u: String) -> Bool? { ranges.contains(Decimal(string: v)! * f, plusMinus: Decimal(string: u)! * f, factor: f) }
        #expect(test("12", "0") == true)
        #expect(test("12.01", "0") == false)
        #expect(test("15", "0") == true)
        #expect(test("11", "0.5") == true)
        #expect(test("11.9", "0.25") == nil)
        #expect(test("13.5", "1") == false)
        // The tolerance band spans the whole slot, so both ends pass but the middle does not.
        #expect(test("13.5", "3") == nil)
        #expect(test("11.5", "5") == nil)
    }
}
