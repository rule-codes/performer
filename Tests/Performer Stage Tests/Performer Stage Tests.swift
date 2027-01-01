#if Stage
    import Rate
    import Signal
    import Standard_Library_Extensions_Test_Support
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

        @Test func `each kettledrum is cut on its own`() throws {
            let notes = [Self.note(Pitch(.d, octave: 3), at: 0), Self.note(Pitch(.a, octave: 2), at: 0.5), Self.note(Pitch(.d, octave: 3), at: 1)]
            let passages = try Performer.Player.timpanist.passages(notes, seconds: 5)
            #expect(passages.map { $0.notes.map(\.pitch) } == [[Pitch(.d, octave: 3), Pitch(.d, octave: 3)], [Pitch(.a, octave: 2)]])
        }

        @Test func `a trumpet's phrase is one passage, and is heard as one sound in the whole room`() throws {
            let notes = [Self.note(Pitch(.g, octave: 4), at: 0), Self.note(Pitch(.c, octave: 5), at: 0.2), Self.note(Pitch(.g, octave: 4), at: 9)]
            let passages = try Performer.Player.trumpeter.passages(notes, seconds: 20)
            #expect(passages.map(\.notes.count) == [2, 1])
            let heard = try Performer.Player.trumpeter.heard(try #require(passages.last), on: nil, interval: 1.0 / 48_000)
            #expect(heard.count == 1)
            #expect(heard[0].contains { $0.magnitude > 0.01 })
        }

        @Test func `each course of a lute is cut on its own, and equal notes far apart make one passage to play`() throws {
            let notes = [
                Self.note(Pitch(.d, octave: 3), at: 1, held: 1),
                Self.note(Pitch(.a, octave: 4), at: 1.2, held: 1),
                Self.note(Pitch(.d, octave: 3), at: 9.7, held: 1),
            ]
            let passages = try Performer.Player.lutenist.passages(notes, seconds: 30, on: Instrument.Lute())
            #expect(passages.map(\.notes.count) == [1, 1, 1])
            #expect(Set(passages.compactMap(\.course)).count == 2)
            #expect(Set(passages.map { Performer.Program<Double>.name($0, played: .lutenist, interval: 1.0 / 48_000) }).count == 2)
        }

        @Test(arguments: [9.1, 9.7, 12.3, 20.1]) func `an equal note is the same passage to play whenever it comes`(again: Double) throws {
            let notes = [Self.note(Pitch(.d, octave: 3), at: 1), Self.note(Pitch(.d, octave: 3), at: again)]
            let passages = try Performer.Player.lutenist.passages(notes, seconds: 60, on: Instrument.Lute())
            #expect(passages.count == 2)
            #expect(Set(passages.map { Performer.Program<Double>.name($0, played: .lutenist, interval: 1.0 / 48_000) }).count == 1)
        }

        @Test func `each string of a bass is cut on its own`() throws {
            let notes = [Self.note(Pitch(.d, octave: 2), at: 0, held: 2), Self.note(Pitch(.g, octave: 2), at: 0.5), Self.note(Pitch(.d, octave: 2), at: 2, held: 2)]
            let passages = try Performer.Player.bassist.passages(notes, seconds: 20)
            #expect(passages.map(\.notes.count) == [2, 1])
            #expect(passages.map(\.course) == [2, 3])
        }

        @Test func `each string of a fiddle plays alone over the whole phrase's plan, a note on a busy string moved lower`() throws {
            let notes = [Self.note(Pitch(.e, octave: 4), at: 3, held: 3), Self.note(Pitch(.f, octave: 4), at: 5, held: 0.5)]
            let passages = try Performer.Player.violinist.passages(notes, seconds: 20)
            #expect(passages.map(\.course) == [0, 1])
            #expect(passages.map(\.notes.count) == [2, 2])
            #expect(passages.map(\.from).first.map { $0 > 1.5 } == true)
            #expect(passages.map(\.from).last == 0)
            #expect(passages.map(\.start).first.map { $0 > 4 } == true)
            let names = passages.map { Performer.Program<Double>.name($0, played: .violinist, interval: 1.0 / 48_000) }
            #expect(Set(names).count == 2)
            var later = passages[0]
            later.from += 0.5
            #expect(Performer.Program<Double>.name(later, played: .violinist, interval: 1.0 / 48_000) != names[0])
        }

        @Test func `each string of a cello plays alone`() throws {
            let notes = [Self.note(Pitch(.d, octave: 3), at: 0, held: 0.2), Self.note(Pitch(.c, octave: 2), at: 2, held: 0.2)]
            #expect(try Performer.Player.cellist.passages(notes, seconds: 20).map(\.course) == [2, 0])
        }

        @Test(arguments: [
            (Performer.Player.lutenist, Pitch(.d, octave: 3)), (.bassist, Pitch(.d, octave: 2)), (.cellist, Pitch(.d, octave: 3)), (.violinist, Pitch(.a, octave: 4)),
        ])
        func `the string a note is on is heard when it plays alone, and not when another does`(player: Performer.Player, pitch: Pitch) throws {
            let lute = Instrument.Lute(cells: 4, count: 8)
            let on = (lute: lute, body: try lute.resonance())
            var passage = try #require(try player.passages([Self.note(pitch, at: 0.005, held: 0.01)], seconds: 0.02, on: lute).first)
            #expect(try player.heard(passage, on: on, interval: 1.0 / 48_000).contains { $0.contains { $0 != 0 } })
            passage.course = passage.course == 0 ? 1 : 0
            #expect(try player.heard(passage, on: on, interval: 1.0 / 48_000).allSatisfy { $0.allSatisfy { $0 == 0 } })
        }

        @Test(.hang) func `effects are heard where they stand, and the program is as long as asked`() async throws {
            let program = Performer.Program(
                parts: [],
                cues: [
                    Performer.Cue(1.0, at: Time.Duration.seconds(0.1), gain: 1, pan: -1, outside: true),
                    Performer.Cue(0.0, at: Time.Duration.seconds(0.2), gain: 1, pan: 0),
                ]
            )
            let (music, effects) = try await program.heard(
                lasting: Time.Duration.seconds(0.5),
                rate: try Rate(48_000),
                gain: { Signal<Double>.Gain($0) },
                sound: { _, seed in seed == 0 ? [1] : [0] }
            )
            #expect(music.count == 24_000)
            #expect(effects.count == 24_000)
            #expect(try abs(effects.channel(0)[4_800] - Float(2).squareRoot()) < 1e-5)
            #expect(try abs(effects.channel(1)[4_800]) < 1e-5)
            await #expect(throws: Performer.Program<Double>.Error.self) {
                try await program.heard(lasting: Time.Duration.seconds(0.5), rate: try Rate(4_000), gain: { Signal<Double>.Gain($0) }, sound: { _, _ in [] })
            }
        }
    }
#endif

#if Stage
    import Byte
    import File_Cache
    import Foundation
    import NIST_FIPS_180

    extension `Performer Stage Tests` {
        @Suite(.hang) struct Program {}
    }

    extension `Performer Stage Tests`.Program {
        static func part(_ player: Performer.Player, _ pitches: [Pitch?], pan: Signal<Double>.Pan = .middle) -> Performer.Part {
            let notes = pitches.enumerated().map { index, pitch in
                Performer.Note(
                    at: Time.Duration.seconds(0.005 + 0.01 * Double(index)),
                    pitch: pitch,
                    strength: 0.6,
                    held: Time.Duration.seconds(0.008)
                )
            }
            return Performer.Part(player, notes, pan: pan, gain: Signal<Double>.Gain(1))
        }

        static var band: Performer.Program<Double> {
            Performer.Program(
                parts: [
                    part(.lutenist, [Pitch(.d, octave: 3), Pitch(.f, octave: 4), nil]),
                    part(.bassist, [Pitch(.d, octave: 2), Pitch(.b, octave: 1), nil]),
                    part(.cellist, [Pitch(.d, octave: 3), Pitch(.e, octave: 3)]),
                    part(.violinist, [Pitch(.a, octave: 4), Pitch(.b, octave: 4)]),
                    part(.trumpeter, [Pitch(.g, octave: 4), Pitch(.c, octave: 5)]),
                    part(.timpanist, [Pitch(.d, octave: 3), Pitch(.a, octave: 2)]),
                ],
                cues: [
                    Performer.Cue(1.0, at: Time.Duration.seconds(0.02), gain: 1, outside: true), Performer.Cue(2.0, at: Time.Duration.seconds(0.03), gain: 1),
                    Performer.Cue(3.0, at: Time.Duration.seconds(0.03), gain: 1, pan: 0.6),
                ]
            )
        }

        static func heard(_ program: Performer.Program<Double>, keeping store: File.Cache?) async throws -> (music: Signal<Float>, effects: Signal<Float>) {
            try await program.heard(
                lasting: Time.Duration.seconds(0.03),
                rate: try Rate(48_000),
                gain: { Signal<Double>.Gain($0) },
                keeping: store,
                sound: { _, _ in [0.5, -0.5] }
            )
        }

        static func power(_ sound: [Float]) -> Float { sound.reduce(0) { $0 + $1 * $1 } }

        static func tried(_ note: Performer.Note) -> Performer.Note {
            var note = note
            note.start = Time.Duration.seconds(0.005)
            note.held = Time.Duration.seconds(0.02)
            return note
        }

        @Test(arguments: [Performer.Player.lutenist, .bassist, .cellist, .violinist, .trumpeter, .timpanist])
        func `every player is heard, and a second hearing reads the kept sound back as it was`(player: Performer.Player) async throws {
            let parts = Self.band.parts.filter { $0.player == player }
            #expect(parts.count == 1)
            let program = Performer.Program(parts: parts, cues: Self.band.cues)
            let directory = try #require(File.Cache.directory("performer-tests-\(UInt64.random(in: 0...UInt64.max))"))
            defer { try? FileManager.default.removeItem(atPath: "\(directory)") }
            let store = File.Cache(directory, limit: .bytes(200_000_000))
            let first = try await Self.heard(program, keeping: store)
            let again = try await Self.heard(program, keeping: store)
            #expect(first.music.count == 1_440)
            #expect(try first.music.channel(0).contains { $0 != 0 })
            #expect(try again.music.channel(0) == first.music.channel(0))
        }

        @Test func `a passage asked twice is played once with a store, and played again without one`() async throws {
            let directory = try #require(File.Cache.directory("performer-tests-\(UInt64.random(in: 0...UInt64.max))"))
            defer { try? FileManager.default.removeItem(atPath: "\(directory)") }
            let store = File.Cache(directory, limit: .bytes(200_000_000))
            let sides = [-1, 1].map { Self.part(.timpanist, [Pitch(.d, octave: 3)], pan: Signal<Double>.Pan($0)) }
            let both = Performer.Program<Double>(parts: sides, cues: [])
            let first = try await Self.heard(both, keeping: store)
            let (left, right) = (try Self.power(first.music.channel(0)), try Self.power(first.music.channel(1)))
            #expect(left > 0 && right < 1.5 * left && left < 1.5 * right, "left \(left), right \(right)")
            let names = try FileManager.default.contentsOfDirectory(atPath: "\(directory)")
            #expect(names.count == 1)
            let name = try #require(names.first)
            let digest = try #require(NIST.FIPS.`180`.Digest(hex: Swift.String(name.dropLast(".entry".count))))
            let key = File.Cache.Key(digest: digest)
            let player = Performer.Player.timpanist
            let tried = try player.tried(Self.tried(sides[0].notes[0]), on: nil, interval: 1.0 / 48_000)
            #expect(tried.contains { $0.contains { $0 != 0 } })
            var hasher = NIST.FIPS.`180`.SHA256.Hasher()
            let passage = try #require(try player.passages(sides[0].notes, seconds: 0.03).first)
            hasher.update([Byte](utf8: Performer.Program<Double>.name(passage, played: player, interval: 1.0 / 48_000)))
            hasher.update(Performer.Program<Double>.bytes(tried))
            #expect(hasher.finalize() == digest)
            let ears = try #require(store.bytes(for: key).flatMap(Performer.Program<Double>.ears))
            try store.keep(Performer.Program<Double>.bytes(ears.map { $0.map { _ in 0 } }), for: key)
            let kept = try await Self.heard(Performer.Program(parts: [sides[0]], cues: []), keeping: store)
            #expect(try kept.music.channel(0).allSatisfy { $0 == 0 })
            let played = try await Self.heard(both, keeping: nil)
            #expect(try played.music.channel(0).contains { $0 != 0 })
            #expect(try played.music.channel(0) == first.music.channel(0))
        }

        @Test func `a program within a length keeps the notes and cues that start before it`() {
            let cut = Self.band.within(Time.Duration.seconds(0.01))
            #expect(cut.parts.allSatisfy { $0.notes.count <= 1 })
            #expect(cut.cues.isEmpty)
            #expect(cut.starts.count == cut.parts.count + 1)
            #expect(Self.band.starts.last?.count == 3)
        }

        @Test func `the program's own store of passages is in the user's caches`() {
            #expect(Performer.passages != nil)
        }
    }
#endif
