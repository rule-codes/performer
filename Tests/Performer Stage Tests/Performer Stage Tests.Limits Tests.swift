#if Stage
    import Rate
    import Signal
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Performer_Stage

    extension `Performer Stage Tests` {
        @Suite(.hang) struct Limits {}
    }

    extension `Performer Stage Tests`.Limits {
        typealias Program = Performer.Program<Double>

        static func note(_ start: Double, held: Double = 0.1, pitch: Pitch? = Pitch(.d, octave: 3)) -> Performer.Note {
            Performer.Note(at: Time.Duration.seconds(start), pitch: pitch, strength: 0.5, held: Time.Duration.seconds(held))
        }

        static func heard(
            _ parts: [Performer.Part] = [],
            _ cues: [Performer.Cue<Double>] = [],
            lasting seconds: Double = 0.01,
            sound: [Double] = [1, 1]
        ) async throws -> (music: Signal<Float>, effects: Signal<Float>) {
            try await Program(parts: parts, cues: cues).heard(
                lasting: Time.Duration.seconds(seconds),
                rate: try Rate(48_000),
                gain: { Signal<Double>.Gain($0) },
                keeping: nil,
                sound: { _, _ in sound }
            )
        }

        static func refused(_ body: () async throws -> Void) async -> Bool {
            do {
                try await body()
                return false
            } catch Program.Error.performer(.uncountable) {
                return true
            } catch {
                return false
            }
        }

        @Test func `a program without a count of samples is refused, and one of no length is empty`() async throws {
            #expect(await Self.refused { _ = try await Self.heard(lasting: .infinity) })
            let nothing = try await Self.heard([], [Performer.Cue(1, at: 0, gain: 1)], lasting: -1)
            #expect(nothing.music.count == 0 && nothing.effects.count == 0)
        }

        @Test func `an effect whose time is no number is refused, outside and inside`() async {
            for outside in [true, false] {
                let cue = Performer.Cue(1.0, at: Time.Duration.seconds(.nan), gain: 1, outside: outside)
                #expect(await Self.refused { _ = try await Self.heard([], [cue]) })
            }
        }

        @Test func `a part with a note that no bow finishes, or that no step reaches, is refused`() async {
            for (player, note) in [(Performer.Player.violinist, Self.note(0, held: .nan)), (.timpanist, Self.note(.nan)), (.timpanist, Self.note(1e300))] {
                let part = Performer.Part(player, [note], pan: .middle, gain: 1)
                #expect(await Self.refused { _ = try await Self.heard([part]) })
            }
        }

        @Test func `a trumpet's note that begins where no sample is counted is refused`() async {
            let part = Performer.Part(.trumpeter, [Self.note(1e300, pitch: Pitch(.g, octave: 4))], pan: .middle, gain: 1)
            #expect(await Self.refused { _ = try await Self.heard([part]) })
        }

        @Test func `a passage of one string silences the others, and one of no string is heard on the whole bass`() throws {
            var generator = SystemRandomNumberGenerator()
            let step = Time.Duration.seconds(1.0 / 96_000)
            let bass = try Instrument.Contrabass().sounding(heard: 2, every: step, using: &generator)
            var passage = Performer.Passage(start: 0, length: 0.002, settle: 0.002, notes: [Self.note(0, pitch: Pitch(.d, octave: 2))])
            let player = try Performer.Bassist(passage.notes)
            #expect(passage.alone(bass).still == bass.still)
            let whole = try passage.heard(by: player, on: passage.alone(bass))
            #expect(try whole == player.heard(on: bass, lasting: 0.002, keeping: 2, settling: 0.002))
            passage.course = 1
            #expect(passage.alone(bass).still == [true, false, true, true])
        }

        @Test func `an effect that begins before the program is heard from where the program begins`() async throws {
            let early = try await Self.heard([], [Performer.Cue(1, at: Time.Duration.seconds(-1.0 / 48_000), gain: 1)], sound: [5, 1])
            let late = try await Self.heard([], [Performer.Cue(1, at: 0, gain: 1)], sound: [1])
            #expect(try early.effects.channel(0) == late.effects.channel(0))
            #expect(try late.effects.channel(0).contains { $0.magnitude > 0.01 })
        }

        @Test func `a note without a time opens a passage of its own`() {
            #expect(Performer.Passage.cut([Self.note(.nan)], seconds: 1).map(\.notes.count) == [1])
        }

        @Test func `sound is added where it falls within the channel, and kept sound of too many ears is left`() throws {
            var channel = [1.0, 1, 1]
            Performer.Passage.add([1, 2, 3, 4, 5], to: &channel, at: -1)
            #expect(channel == [3, 4, 5])
            Performer.Passage.add([7, 7], to: &channel, at: 2)
            #expect(channel == [3, 4, 12])
            var channels = [[0.0, 0], [0.0, 0]]
            let passage = Performer.Passage(start: 1, length: 1, settle: 1, notes: [])
            try passage.lay([[1, 1], [2, 2], [3, 3]], on: &channels, hertz: 1)
            #expect(channels == [[0, 1], [0, 2]])
            try passage.lay([[1, 1]], on: &channels, hertz: 1)
            #expect(channels == [[0, 2], [0, 2]])
            #expect(throws: Performer.Error.uncountable) { try passage.lay([[1]], on: &channels, hertz: .infinity) }
        }

        @Test func `a drum has no part in notes without a pitch, and a lutenist without a lute plays nothing`() throws {
            #expect(try Performer.Player.timpanist.passages([Self.note(0, pitch: nil)], seconds: 1).isEmpty)
            let whole = try Performer.Player.lutenist.passages([Self.note(0), Self.note(0.1, pitch: Pitch(.a, octave: 4))], seconds: 1)
            #expect(whole.map(\.notes.count) == [2] && whole.map(\.course) == [nil])
            #expect(try Performer.Player.lutenist.heard(whole[0], on: nil, interval: 1.0 / 48_000).isEmpty)
        }

        @Test func `a lute whose strings cannot ring as asked is refused`() throws {
            let small = Instrument.Lute(cells: 4, count: 8)
            let ring = Instrument.Ring(low: Time.Duration.seconds(5), high: Time.Duration.seconds(50), top: Frequency.hertz(2_500))
            let passage = Performer.Passage(start: 0, length: 0.001, settle: 0.001, notes: [Self.note(0)])
            #expect(throws: Performer.Player.Failure.self) {
                try Performer.Player.lutenist.heard(passage, on: (Instrument.Lute(ringing: .fitted(ring)), small.resonance()), interval: 1.0 / 48_000)
            }
        }

        @Test func `a string touched after the program has ended is left out`() throws {
            let notes = [Self.note(0, held: 0.1, pitch: Pitch(.e, octave: 4)), Self.note(0.9, held: 0.2, pitch: Pitch(.g, octave: 3))]
            #expect(try Performer.Player.violinist.passages(notes, seconds: 20).map(\.course) == [0, 1])
            #expect(try Performer.Player.violinist.passages(notes, seconds: 0.3).map(\.course) == [1])
        }

        @Test func `a string touched just as its phrase ends is left out`() throws {
            let passages = try Performer.Player.bowed([Self.note(0)], seconds: 1) { _ in [[(start: 0, end: 0.1)], [(start: 1.5, end: 2)]] }
            #expect(passages.map(\.course) == [0])
        }

        @Test func `bytes with too many ears, or with a rest, are refused`() {
            #expect(Program.ears([]) == nil)
            #expect(Program.ears(Program.bytes([[Double]](repeating: [1], count: 16)))?.count == 16)
            #expect(Program.ears(Program.bytes([[Double]](repeating: [1], count: 17))) == nil)
            #expect(Program.ears(Program.bytes([[1]]) + Program.bytes([])) == nil)
        }
    }
#endif

#if Stage
    import File_Cache
    import Foundation

    extension `Performer Stage Tests`.Limits {
        @Test func `a store that keeps nothing changes nothing that is heard, and a part without a pitch is silent`() async throws {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("performer-tests-\(UInt64.random(in: 0...UInt64.max))")
            try Data([1]).write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let store = File.Cache(try File.Directory(validating: file.path), limit: .bytes(1_000))
            let drum = Performer.Part(.timpanist, [Self.note(0.003)], pan: .middle, gain: 1)
            let mute = Performer.Part(.timpanist, [Self.note(0, pitch: nil)], pan: .middle, gain: 1)
            func music(_ part: Performer.Part, keeping store: File.Cache?) async throws -> [Float] {
                try await Program(parts: [part], cues: []).heard(
                    lasting: Time.Duration.seconds(0.015),
                    rate: try Rate(48_000),
                    gain: { Signal<Double>.Gain($0) },
                    keeping: store,
                    sound: { _, _ in [] }
                ).music.samples
            }
            let played = try await music(drum, keeping: nil)
            #expect(played.contains { $0 != 0 })
            #expect(try await music(drum, keeping: store) == played)
            #expect(try await music(mute, keeping: store).allSatisfy { $0 == 0 })
            var loud = Self.note(0)
            loud.strength = .nan
            let unbowed = Performer.Part(.violinist, [loud], pan: .middle, gain: 1)
            #expect(await Self.refused { _ = try await music(unbowed, keeping: store) })
        }
    }
#endif
