#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Performer
    import Testing

    extension Allocations {
        // CEILING: The directions of the two ears, the silence both ears begin with, and the list of the ears are one array each.
        @Test
        func `Performer.Timpanist.heard(toward:lasting:every:keeping:below:in:using:) holds the sound of each ear`() {
            var generator = Ticks()
            let player = Performer.Timpanist([])
            Self.record("Performer.Timpanist.heard(toward:lasting:every:keeping:below:in:using:)", expected: 3) {
                do throws(Performer.Error) {
                    Benchmark.consume(try player.heard(lasting: 0.01, every: Time.Duration.seconds(1.0 / 48_000), using: &generator))
                } catch {
                    Issue.record(error)
                }
            }
        }
    }
#endif
