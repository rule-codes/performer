import Performer
import Testing

extension `Performer Tests` {
    @Suite struct Wander {}
}

extension `Performer Tests`.Wander {
    @Test func `a seed gives the same wander as before`() {
        let wander = Performer.Wander(seed: 3)
        let values = [0.0, 0.25, 1.5, 10.125].map { wander.value(at: $0, rate: 3, channel: 7).bitPattern }
        #expect(values == [13_822_021_925_039_492_038, 13_825_565_909_895_633_600, 13_826_295_441_328_301_382, 4_593_968_337_722_780_820])
    }
}
