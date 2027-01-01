#if Stage
    import Byte
    import File_Cache
    import Foundation
    import Rate
    import Signal
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Testing

    @testable import Performer_Stage

    extension `Performer Stage Tests` {
        @Suite(.hang) struct Kept {}
    }

    extension `Performer Stage Tests`.Kept {
        typealias Program = Performer.Program<Double>

        final class Studio: Sendable {
            let store: File.Cache
            let path: Swift.String
            // SAFETY: the effects are made on the threads of one hearing, and read after it.
            let made = Mutex<[Double]>([])

            init() throws {
                path = NSTemporaryDirectory() + "performer-kept-\(UUID().uuidString)"
                store = File.Cache(try File.Directory(validating: path))
            }

            deinit { try? FileManager.default.removeItem(atPath: path) }
        }

        static func edition(_ digit: Character) throws -> File.Cache.Edition {
            try #require(File.Cache.Edition(hex: Swift.String(repeating: digit, count: 64)))
        }

        static func cue(_ effect: Double, at time: Double, pan: Signal<Double>.Pan = .middle) -> Performer.Cue<Double> {
            Performer.Cue(effect, at: Time.Duration.seconds(time), gain: 1, pan: pan)
        }

        static let drum = Performer.Part(
            .timpanist,
            [Performer.Note(at: Time.Duration.seconds(0.003), pitch: Pitch(.d, octave: 3), strength: 0.5, held: Time.Duration.seconds(0.01))],
            pan: .middle,
            gain: 1
        )

        static func heard(
            _ cues: [Performer.Cue<Double>],
            in studio: Studio,
            players: Character? = "a",
            effects: Character? = "b"
        ) async throws -> (music: [Float], effects: [Float], made: [Double]) {
            studio.made.withLock { $0 = [] }
            let (music, sounds) = try await Program(parts: [drum], cues: cues).heard(
                lasting: Time.Duration.seconds(0.02),
                rate: try Rate(48_000),
                gain: { _ in 1 },
                keeping: studio.store,
                editions: (players: try players.map(edition), effects: try effects.map(edition)),
                sound: { effect, seed in
                    studio.made.withLock { $0.append(effect) }
                    return [effect, Double(seed % 1_000) / 1_000]
                }
            )
            return (music.samples, sounds.samples, studio.made.withLock { $0.sorted() })
        }

        @Test func `a second hearing reads the music and the effects in their rooms, and plays no instrument, effect or room`() async throws {
            let studio = try Studio()
            let cues = [Self.cue(1, at: 0.001), Self.cue(2, at: 0.002, pan: 0.5)]
            let first = try await Self.heard(cues, in: studio)
            #expect(first.made == [1, 2])
            #expect(first.music.contains { $0 != 0 } && first.effects.contains { $0 != 0 })
            let names = Set(try FileManager.default.contentsOfDirectory(atPath: studio.path))
            #expect(names.count == 5)
            let again = try await Self.heard(cues, in: studio)
            #expect(again.made.isEmpty)
            #expect(again.music == first.music && again.effects == first.effects)

            for name in names {
                let file = URL(fileURLWithPath: studio.path).appendingPathComponent(name)
                if try Data(contentsOf: file).count != 64 + 8 * 960 { try FileManager.default.removeItem(at: file) }
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: studio.path).count == 2)
            _ = try await Self.heard(cues, in: studio)
            #expect(try FileManager.default.contentsOfDirectory(atPath: studio.path).count == 2)
        }

        @Test func `a changed cue makes only its own effect again, and a cue added before the others changes none of them`() async throws {
            let studio = try Studio()
            let cues = [Self.cue(1, at: 0.001), Self.cue(2, at: 0.002), Self.cue(3, at: 0.003)]
            let first = try await Self.heard(cues, in: studio)
            var changed = cues
            changed[1].effect = 5
            let other = try await Self.heard(changed, in: studio)
            #expect(other.made == [5])
            #expect(other.effects != first.effects && other.music == first.music)
            #expect(try await Self.heard([Self.cue(4, at: 0)] + cues, in: studio).made == [4])
            changed = cues
            changed[2].gain = 0.5
            let softer = try await Self.heard(changed, in: studio)
            #expect(softer.made.isEmpty && softer.effects != first.effects)
            #expect(Program(parts: [], cues: [Self.cue(4, at: 0)] + cues).takes.dropFirst().map(\.seed) == Program(parts: [], cues: cues).takes.map(\.seed))
        }

        @Test func `equal cues at one time sound apart`() {
            let takes = Program(parts: [], cues: [Self.cue(1, at: 0), Self.cue(1, at: 0), Self.cue(1, at: 1)]).takes
            #expect(Set(takes.map(\.seed)).count == 3)
        }

        @Test func `other code of the effects makes them again, and other code of the players makes everything again`() async throws {
            let studio = try Studio()
            let cues = [Self.cue(1, at: 0.001)]
            let first = try await Self.heard(cues, in: studio)
            let passages = try FileManager.default.contentsOfDirectory(atPath: studio.path).count
            #expect(passages == 4)
            #expect(try await Self.heard(cues, in: studio, effects: "c").made == [1])
            #expect(try FileManager.default.contentsOfDirectory(atPath: studio.path).count == 6)
            let other = try await Self.heard(cues, in: studio, players: "d")
            #expect(other.made == [1])
            #expect(other.music == first.music)
            #expect(try FileManager.default.contentsOfDirectory(atPath: studio.path).count == 10)
        }

        @Test func `effects that no edition answers for are made each time and not kept`() async throws {
            let studio = try Studio()
            let cues = [Self.cue(1, at: 0.001)]
            for _ in 0..<2 { #expect(try await Self.heard(cues, in: studio, effects: nil).made == [1]) }
            #expect(try FileManager.default.contentsOfDirectory(atPath: studio.path).count == 2)
            let bare = try Studio()
            #expect(try await Self.heard(cues, in: bare, players: nil).made == [1])
            #expect(!FileManager.default.fileExists(atPath: bare.path))
        }

        @Test func `an effect that cannot be described is heard and not kept`() async throws {
            struct Opaque: Sendable { let sound: @Sendable () -> Double }
            let studio = try Studio()
            let program = Performer.Program(parts: [], cues: [Performer.Cue(Opaque { 1 }, at: 0, gain: 1)])
            #expect(program.takes.map(\.described) == [false])
            let heard = try await program.heard(
                lasting: Time.Duration.seconds(0.02),
                rate: try Rate(48_000),
                gain: { _ in 1 },
                keeping: studio.store,
                editions: (players: try Self.edition("a"), effects: try Self.edition("b")),
                sound: { effect, _ in [effect.sound()] }
            )
            #expect(heard.effects.samples.contains { $0 != 0 })
            #expect(try FileManager.default.contentsOfDirectory(atPath: studio.path).count == 1)
        }

        @Test func `kept channels of another length are refused`() {
            let channels: [[Float]] = [[1, -0.0, .pi], [0.5, 2, 3]]
            let bytes = Performer.Shelf.bytes(channels)
            #expect(Performer.Shelf.channels(bytes, count: 3) == channels)
            #expect(Performer.Shelf.channels(bytes, count: 2) == nil)
            #expect(Performer.Shelf.channels(Array(bytes.dropLast()), count: 3) == nil)
            #expect(Performer.Shelf.channels([], count: 0) == [[], []])
        }
    }
#endif
