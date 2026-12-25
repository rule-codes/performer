#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Performer
    import Testing

    extension Allocations {
        struct Ticks: RandomNumberGenerator {
            var state: UInt64 = 0
            mutating func next() -> UInt64 {
                state &+= 0x9E37_79B9_7F4A_7C15
                return state
            }
        }

        // CEILING: The table of deviations that the value holds is one array.
        @Test
        func `Performer.Drift.init(beat:deviation:exponent:count:using:) holds its table`() {
            var generator = Ticks()
            Self.record("Performer.Drift.init(beat:deviation:exponent:count:using:)", expected: 1) {
                Benchmark.consume(Performer.Drift(using: &generator))
            }
        }
    }
#endif
