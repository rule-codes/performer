#if Stage
    import Rate
    import Signal
    import Testing

    @testable import Performer_Stage

    enum `Performer Stage Tests` {}

    extension `Performer Stage Tests` {
        @Suite struct Stage {}
    }

    extension `Performer Stage Tests`.Stage {
        static func note(_ pitch: Pitch, at start: Double, held: Double = 0.1) -> Performer.Note {
            Performer.Note(at: Time.Duration.seconds(start), pitch: pitch, strength: 0.5, held: Time.Duration.seconds(held))
        }

        @Test func `a part is cut where no note is held for a second, its notes timed from the passage's start`() {
            let notes = [0.2, 1, 12].map { Self.note(Pitch(.d, octave: 3), at: $0) }
            let passages = Performer.Passage.cut(notes, seconds: 15)
            #expect(passages.map(\.start) == [0, 11.5])
            #expect(passages.map(\.notes.count) == [2, 1])
            #expect(passages.first?.settle == 1.1)
            #expect(passages.first?.length == 7.1)
            #expect(passages.last?.notes.first?.start.underlying == 0.5)
            #expect(passages.last?.length == 3.5)
        }

        @Test func `what each ear heard is read back from its bytes as it was, and other bytes are refused`() {
            let ears = [[0.5, -1.25, .pi], [3, 0, -0.0]]
            let bytes = Performer.Program<Double>.bytes(ears)
            #expect(Performer.Program<Double>.ears(bytes) == ears)
            #expect(Performer.Program<Double>.ears(Swift.Array(bytes.dropLast())) == nil)
        }

        @Test func `each kettledrum is cut on its own`() {
            let notes = [Self.note(Pitch(.d, octave: 3), at: 0), Self.note(Pitch(.a, octave: 2), at: 0.5), Self.note(Pitch(.d, octave: 3), at: 1)]
            #expect(Performer.Player.timpanist.passages(notes, seconds: 5).map(\.notes.count) == [2, 1])
        }

        @Test func `each course of a lute is cut on its own, and equal notes far apart make one passage to play`() {
            let notes = [
                Self.note(Pitch(.d, octave: 3), at: 1, held: 1),
                Self.note(Pitch(.a, octave: 4), at: 1.2, held: 1),
                Self.note(Pitch(.d, octave: 3), at: 9.7, held: 1),
            ]
            let passages = Performer.Player.lutenist.passages(notes, seconds: 30, on: Instrument.Lute())
            #expect(passages.map(\.notes.count) == [1, 1, 1])
            #expect(Set(passages.compactMap(\.course)).count == 2)
            #expect(Set(passages.map { Performer.Program<Double>.name($0, played: .lutenist, interval: 1.0 / 48_000) }).count == 2)
        }

        @Test func `each string of a bass is cut on its own`() {
            let notes = [Self.note(Pitch(.d, octave: 2), at: 0, held: 2), Self.note(Pitch(.g, octave: 2), at: 0.5), Self.note(Pitch(.d, octave: 2), at: 2, held: 2)]
            let passages = Performer.Player.bassist.passages(notes, seconds: 20)
            #expect(passages.map(\.notes.count) == [2, 1])
            #expect(passages.map(\.course) == [2, 3])
        }

        @Test func `each string of a fiddle plays alone over the whole phrase's plan, a note on a busy string moved lower`() {
            let notes = [Self.note(Pitch(.e, octave: 4), at: 3, held: 3), Self.note(Pitch(.f, octave: 4), at: 5, held: 0.5)]
            let passages = Performer.Player.violinist.passages(notes, seconds: 20)
            #expect(passages.map(\.course) == [0, 1])
            #expect(passages.map(\.notes.count) == [2, 2])
            #expect(passages.map(\.from).first.map { $0 > 1.5 } == true)
            #expect(passages.map(\.from).last == 0)
            #expect(passages.map(\.start).first.map { $0 > 4 } == true)
            let names = passages.map { Performer.Program<Double>.name($0, played: .violinist, interval: 1.0 / 48_000) }
            #expect(Set(names).count == 2)
        }

        @Test func `effects are heard where they stand, and the program is as long as asked`() throws {
            let program = Performer.Program(
                parts: [],
                cues: [
                    Performer.Cue(1.0, at: Time.Duration.seconds(0.1), gain: 1, pan: -1, outside: true),
                    Performer.Cue(0.0, at: Time.Duration.seconds(0.2), gain: 1, pan: 0),
                ]
            )
            let (music, effects) = try program.heard(
                lasting: Time.Duration.seconds(0.5),
                rate: try Rate(48_000),
                gain: { Signal<Double>.Gain($0) },
                sound: { _, seed in seed == 0 ? [1] : [0] }
            )
            #expect(music.count == 24_000)
            #expect(effects.count == 24_000)
            #expect(abs(effects.channel(0)[4_800] - Float(2).squareRoot()) < 1e-5)
            #expect(abs(effects.channel(1)[4_800]) < 1e-5)
            #expect(throws: Performer.Program<Double>.Error.self) {
                try program.heard(lasting: Time.Duration.seconds(0.5), rate: try Rate(4_000), gain: { Signal<Double>.Gain($0) }, sound: { _, _ in [] })
            }
        }
    }
#endif
