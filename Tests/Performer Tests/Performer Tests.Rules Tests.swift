import Dependency
import Foundation
import Performer
import Testing

extension `Performer Tests` {
    @Suite struct Rules {}
}

extension `Performer Tests`.Rules {
    /// A note `every` seconds apart for each pitch, all at strength 0.5, held to the next.
    static func run(_ semitones: [Int], every: Double) -> [Performer.Note] {
        semitones.indices.map { index in
            Performer.Note(
                at: Time.Duration.seconds(Double(index) * every),
                pitch: Pitch(semitones: semitones[index]),
                strength: 0.5,
                held: Time.Duration.seconds(every)
            )
        }
    }

    static func decibels(_ a: Double, over b: Double) -> Double { 20 * log10(a / b) }

    @Test func `A phrase is written as its notes, and a for loop writes many`() {
        let following = (1..<4).map { index in
            Performer.Note(
                at: Time.Duration.seconds(0.5 * Double(index)),
                pitch: Pitch(.a, octave: 3),
                strength: 0.5,
                held: 0.5
            )
        }
        let score = Performer.Phrase {
            Performer.Note(at: 0, pitch: Pitch(.g, octave: 3), strength: 0.5, held: 0.5)
            for note in following { note }
        }
        let sheet = score.sheet
        #expect(sheet.notes.count == 4)
        #expect(sheet.phrases == [0..<4])
        #expect(sheet.notes[2].start == Time.Duration.seconds(1.0))
    }

    @Test func `High loud: three decibels an octave, none at middle C`() {
        let rules = Performer.Rules(phrase: 0, high: 1, contrast: 0, ritard: 0)
        let played = rules.perform(Performer.Sheet(Self.run([48, 60, 36], every: 1)), drift: .none)
        #expect(abs(Self.decibels(played[0].strength, over: 0.5)) < 1e-12)
        #expect(abs(Self.decibels(played[1].strength, over: 0.5) - 3) < 1e-9)
        #expect(abs(Self.decibels(played[2].strength, over: 0.5) + 3) < 1e-9)
        #expect(played.map(\.start) == [0, 1, 2].map { Time.Duration.seconds($0) })
    }

    @Test func `Duration contrast: a 200 ms note is 16.5 ms shorter and 0.825 dB softer, a 700 ms note untouched`() {
        let rules = Performer.Rules(phrase: 0, high: 0, contrast: 1, ritard: 0)
        let short = rules.perform(Performer.Sheet(Self.run([48, 48, 48], every: 0.2)), drift: .none)
        #expect(abs((short[1].start - short[0].start).underlying - (0.2 - 0.0165)) < 1e-12)
        #expect(abs(Self.decibels(short[0].strength, over: 0.5) + 0.825) < 1e-9)
        let long = rules.perform(Performer.Sheet(Self.run([48, 48, 48], every: 0.7)), drift: .none)
        #expect(abs((long[1].start - long[0].start).underlying - 0.7) < 1e-12)
        #expect(long[0].strength == 0.5)
    }

    @Test func `Phrase arch: slow to start, nominal at the turn, slowest and softest toward the end`() {
        let rules = Performer.Rules(phrase: 1.5, turn: 0.3, high: 0, contrast: 0, ritard: 0)
        var sheet = Performer.Sheet(Self.run(Array(repeating: 48, count: 11), every: 0.7))
        sheet.phrases = [0..<11]
        let played = rules.perform(sheet, drift: .none)
        let intervals = zip(played.dropFirst(), played).map { ($0.start - $1.start).underlying }
        // The first note is 0.1 K = 15% longer and 0.5 K = 0.75 dB softer; the note at 30% is as written.
        #expect(abs(intervals[0] / 0.7 - 1.15) < 1e-12)
        #expect(abs(Self.decibels(played[0].strength, over: 0.5) + 0.75) < 1e-9)
        #expect(abs(intervals[3] / 0.7 - 1) < 1e-12)
        // From the turn the notes lengthen to 0.2 K = 30% at the end; the last note's level is left alone.
        #expect(zip(intervals.dropFirst(4), intervals.dropFirst(3)).allSatisfy { $0 > $1 })
        #expect(abs(played[10].held.underlying / 0.7 - 1.3) < 1e-12)
        #expect(played[10].strength == 0.5)
    }

    @Test func `Final ritard: the last 1.3 s slow as a runner stops, to a quarter of the tempo`() {
        let rules = Performer.Rules(phrase: 0, high: 0, contrast: 0, ritard: 1)
        let played = rules.perform(
            Performer.Sheet(Self.run(Array(repeating: 48, count: 12), every: 0.25)),
            drift: .none
        )
        let intervals = zip(played.dropFirst(), played).map { ($0.start - $1.start).underlying }
        // Before the last 1.3 s, as written.
        #expect(intervals.prefix(5).allSatisfy { abs($0 - 0.25) < 1e-12 })
        #expect(zip(intervals.dropFirst(6), intervals.dropFirst(5)).allSatisfy { $0 > $1 })
        // The span's length at v(x) = [1 + (w³ − 1)x]^(1/3), w = 1/4: ∫ dx / v = (1 − w²) / ((1 − w³)(2/3)).
        let w = 0.25
        let stretched = (played[11].start - played[11 - 5].start).underlying
        let span = 1.3
        let from = 2.75 - span
        let start = Double(6) * 0.25 - from
        func reached(_ x: Double) -> Double {
            let a = w * w * w - 1
            return span * (pow(1 + a * x, 2.0 / 3) - 1) / (a * 2.0 / 3)
        }
        #expect(abs(stretched - (reached(1) - reached(start / span))) < 1e-9)
        #expect(played[11].held.underlying >= 1.25 * intervals[10] - 1e-12)
    }

    @Test func `Drift: 15 ms deviations of zero mean that wander slowly, the same for every player who shares it`() {
        var generator = `Performer Tests`.Seeded(state: 7)
        let drift = Performer.Drift(using: &generator)
        let values = drift.deviations.map(\.underlying)
        let mean = values.reduce(0, +) / Double(values.count)
        let spread = (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)).squareRoot()
        #expect(abs(mean) < 1e-12)
        #expect(abs(spread - 0.015) < 1e-12)
        // 1/f noise is close to its neighbour; white noise would not be.
        let lagged = zip(values.dropFirst(), values).reduce(0) { $0 + $1.0 * $1.1 } / Double(values.dropFirst().count)
        #expect(lagged / (spread * spread) > 0.5)
        // Bound once, it moves both players' notes alike.
        let notes = Self.run([48, 50, 52, 53], every: 0.3)
        let (bass, lute) = Dependency.Scope.with {
            $0[Performer.Drift.Shared.self] = drift
        } operation: {
            (Performer.Rules.none.perform(Performer.Sheet(notes)), Performer.Rules.none.perform(Performer.Sheet(notes)))
        }
        #expect(bass == lute)
        #expect(bass.map(\.start) != notes.map(\.start))
        #expect(Performer.Rules.none.perform(Performer.Sheet(notes)).map(\.start) == notes.map(\.start))
    }
}
