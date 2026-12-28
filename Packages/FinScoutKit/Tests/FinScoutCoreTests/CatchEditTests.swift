import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures

private typealias S = Synthetic
private let zone = "America/New_York"
private let home = Coordinate(latitude: 33, longitude: -84)
private func reading(_ at: Date = S.now) -> LocationFix { LocationFix(coordinate: home, horizontalAccuracy: 5, takenAt: at) }
private func draft(_ at: Date = S.now) -> CatchDraft { CatchDraft(caughtAt: at, timeZoneID: zone) }
private let monthsAgo = S.now.addingTimeInterval(-86_400 * 90)

@Suite("Position belongs to the catch") struct CatchPositionTests {
    @Test("An old photo does not take the phone's current position, even with the preference on") func oldPhoto() {
        var d = draft()
        d.useLibraryPhotoDate(monthsAgo, now: S.now)
        #expect(d.caughtAt == monthsAgo)
        let p = d.position(after: reading(), current: nil, keeps: true, prefersPosition: true)
        #expect(!p.keeps && p.fix == reading())
        d.keepsPosition = p.keeps
        d.setPlace(RecordedPlace(jurisdictionID: S.state, fix: p.fix))
        #expect(d.unmatchedFix != nil)
        #expect(d.record(now: S.now, evaluation: nil).place.fix == nil)
        // The angler is back at the same spot and says so.
        d.keepsPosition = true
        #expect(d.record(now: S.now, evaluation: nil).place.fix == reading())
    }

    @Test("A photo without a usable date gives no reason to trust the current position") func undatedPhoto() {
        for date in [nil, S.now.addingTimeInterval(60)] {
            var d = draft()
            d.useLibraryPhotoDate(date, now: S.now)
            #expect(d.caughtAt == S.now && !d.matchesCatch(reading()))
            #expect(!d.position(after: reading(), current: nil, keeps: false, prefersPosition: true).keeps)
            // Setting the time by hand settles it.
            d.setCaughtAt(S.now)
            #expect(d.matchesCatch(reading()))
        }
    }

    @Test("Moving the catch to another time drops a position read before") func timeChanged() {
        var d = draft()
        d.keepsPosition = true
        d.setPlace(RecordedPlace(jurisdictionID: S.state, fix: reading()))
        d.setCaughtAt(S.now.addingTimeInterval(-600))
        #expect(d.record(now: S.now, evaluation: nil).place.fix != nil)
        d.setCaughtAt(monthsAgo)
        #expect(d.record(now: S.now, evaluation: nil).place.fix == nil)

        var photo = draft()
        photo.keepsPosition = true
        photo.setPlace(RecordedPlace(jurisdictionID: S.state, fix: reading()))
        photo.useLibraryPhotoDate(monthsAgo, now: S.now)
        #expect(photo.record(now: S.now, evaluation: nil).place.fix == nil)
    }

    @Test("A fresh catch keeps its position as before") func freshCatch() {
        var d = draft()
        d.usedCamera()
        #expect(d.position(after: reading(), current: nil, keeps: false, prefersPosition: true) == (reading(), true))
        #expect(d.position(after: reading(), current: nil, keeps: false, prefersPosition: false) == (reading(), false))
        // A library photo added later does not move a catch whose time is known.
        d.useLibraryPhotoDate(monthsAgo, now: S.now)
        d.useLibraryPhotoDate(nil, now: S.now)
        #expect(d.caughtAt == S.now && d.timeBasis == .known)
    }

    @Test("Editing keeps the saved position, whatever the phone says now") func editing() {
        let spot = LocationFix(coordinate: Coordinate(latitude: 31, longitude: -81), horizontalAccuracy: 5, takenAt: monthsAgo)
        let saved = CatchRecord(createdAt: monthsAgo, caughtAt: monthsAgo, timeZoneID: zone, place: RecordedPlace(jurisdictionID: S.state, fix: spot))
        var d = CatchDraft(saved)
        #expect(d.position(after: reading(), current: spot, keeps: true, prefersPosition: true) == (spot, true))
        d.setCaughtAt(monthsAgo.addingTimeInterval(-7_200))
        #expect(d.record(now: S.now, evaluation: nil).place.fix == spot)
        #expect(d.unmatchedFix == spot, "the form still offers to remove it")
    }
}

@Suite("Rule check after an edit") struct CheckAfterEditTests {
    private func check(_ d: CatchDraft) -> Evaluation {
        RuleEvaluator(environment: .testing).evaluate(d.request(resolver: LocationResolver(boundaries: StateBoundaries(outlines: [])), pack: S.pack(), asOf: S.now), pack: S.pack())
    }
    private func saved() -> Journal {
        var d = draft(S.request().caughtAt)
        d.identity = .confirmed(S.bass); d.length = S.length("14")
        d.setPlace(RecordedPlace(jurisdictionID: S.state, waterbodyID: S.lake))
        d.counts["bag"] = CountFact(alreadyKept: 0, isComplete: true)
        var j = Journal()
        j.add(d.record(now: S.now, evaluation: check(d)))
        return j
    }

    @Test("A new length brings a new check, not an empty one") func length() {
        var j = saved()
        #expect(j.catches[0].lastVerdict == .meetsChecked)
        var d = CatchDraft(j.catches[0]); d.length = S.length("3")
        let e = check(d)
        j.update(d.record(now: S.now, evaluation: e), at: S.now, check: e)
        #expect(j.catches[0].lastVerdict == .doesNotMeet)
        #expect(j.catches[0].rulePackVersion == e.rulePackVersion && e.rulePackVersion != nil)
        #expect(j.catches[0].corrections.map(\.summary) == ["Changed length"])
    }

    @Test("Editing only the notes leaves the check alone, unless it was done again") func notes() {
        var j = saved()
        var d = CatchDraft(j.catches[0]); d.notes = "Windy"
        // The answers are not stored, so a silent new check would know less than the first one.
        let e = check(d)
        #expect(e.verdict == .cannotVerify)
        j.update(d.record(now: S.now, evaluation: e), at: S.now, check: e)
        #expect(j.catches[0].lastVerdict == .meetsChecked && j.catches[0].notes == "Windy")
        j.update(d.record(now: S.now, evaluation: e), at: S.now, check: e, isRecheck: true)
        #expect(j.catches[0].lastVerdict == .cannotVerify)
    }

    @Test("Removing the species leaves no check") func noSpecies() {
        var j = saved()
        var d = CatchDraft(j.catches[0]); d.identity = .unknown
        j.update(d.record(now: S.now, evaluation: nil), at: S.now)
        #expect(j.catches[0].lastVerdict == nil && j.catches[0].rulePackVersion == nil)
    }
}
