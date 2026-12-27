import FinScoutCore
import Testing

@Suite("Map clusters") struct PlaceClusterTests {
    private func place(_ id: String, _ lat: Double, _ lon: Double) -> AccessPoint {
        AccessPoint(id: id, sourceID: "s", name: id, kinds: [.bank], latitude: lat, longitude: lon, verification: .verified)
    }
    private var many: [AccessPoint] { (0..<40).map { place("p\($0)", 33 + Double($0 % 8) * 0.11, -84 + Double($0 / 8) * 0.13) } }

    @Test func nothingIsLostOrRepeated() {
        for span in [6.0, 1.3, 0.5, 0.1, 0.01] {
            let ids = PlaceCluster.group(many, latitudeSpan: span).flatMap(\.points).map(\.id)
            #expect(ids.count == 40 && Set(ids).count == 40)
        }
    }
    @Test func groupsFarOutAndSeparatesCloseIn() {
        #expect(PlaceCluster.group(many, latitudeSpan: 6).count < 10)
        #expect(PlaceCluster.group(many, latitudeSpan: 0.03).count == 40)
    }
    @Test func selectedPlaceKeepsItsOwnPin() {
        let g = PlaceCluster.group(many, latitudeSpan: 6, selected: "p9")
        #expect(g.contains { $0.points.map(\.id) == ["p9"] })
        #expect(!g.contains { $0.points.count > 1 && $0.points.contains { $0.id == "p9" } })
    }
    @Test("A pier 20 m from a ramp shares a pin until the map is close enough to tap both") func neighbors() {
        // The pair sits across a grid line on purpose.
        let pair = [place("ramp", 31.99991, -81.2), place("pier", 32.00009, -81.2)]
        for span in [4.0, 1, 0.25, 0.0625, 0.01] { #expect(PlaceCluster.group(pair, latitudeSpan: span).count == 1, "span \(span)") }
        #expect(PlaceCluster.group(pair, latitudeSpan: 0.003).count == 2)
    }
    @Test func clustersHaveUniqueIDs() {
        let g = PlaceCluster.group(many, latitudeSpan: 1)
        #expect(Set(g.map(\.id)).count == g.count)
    }
}
