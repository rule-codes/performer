import Foundation
import Performer
import Random
import Testing

extension `Performer Tests` {
    @Suite struct Rules {}
}

extension `Performer Tests`.Rules {
    static func run(_ semitones: [Int], every: Double) -> [Performer.Note] {
        semitones.indices.map { index in
            Performer.Note(
                at: Time.Duration.seconds(Double(index) * every),
                pitch: Pitch(semitones: Integer(semitones[index])),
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
        #expect(abs(intervals[0] / 0.7 - 1.15) < 1e-12)
        #expect(abs(Self.decibels(played[0].strength, over: 0.5) + 0.75) < 1e-9)
        #expect(abs(intervals[3] / 0.7 - 1) < 1e-12)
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
        #expect(intervals.prefix(5).allSatisfy { abs($0 - 0.25) < 1e-12 })
        #expect(zip(intervals.dropFirst(6), intervals.dropFirst(5)).allSatisfy { $0 > $1 })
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
        var generator = Random.Splitmix64(seed: 7)
        let drift = Performer.Drift(using: &generator)
        let values = drift.deviations.map(\.underlying)
        let mean = values.reduce(0, +) / Double(values.count)
        let spread = (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)).squareRoot()
        #expect(abs(mean) < 1e-12)
        #expect(abs(spread - 0.015) < 1e-12)
        let lagged = zip(values.dropFirst(), values).reduce(0) { $0 + $1.0 * $1.1 } / Double(values.dropFirst().count)
        #expect(lagged / (spread * spread) > 0.5)
        let notes = Self.run([48, 50, 52, 53], every: 0.3)
        let bass = Performer.Rules.none.perform(Performer.Sheet(notes), drift: drift)
        let lute = Performer.Rules.none.perform(Performer.Sheet(notes), drift: drift)
        #expect(bass == lute)
        #expect(bass.map(\.start) != notes.map(\.start))
        #expect(Performer.Rules.none.perform(Performer.Sheet(notes)).map(\.start) == notes.map(\.start))
    }
}

extension `Performer Tests`.Rules {
    static func together(_ starts: [Double], pitch: Pitch? = Pitch(semitones: 48)) -> [Performer.Note] {
        starts.map { .init(at: Time.Duration.seconds($0), pitch: pitch, strength: 0.5, held: 0.7) }
    }

    @Test func `Notes are performed in the order of their times, however the sheet lists them`() {
        let notes = Self.run([48, 50, 52, 53], every: 0.4)
        #expect(Performer.Rules().perform(Performer.Sheet(notes.reversed())) == Performer.Rules().perform(Performer.Sheet(notes)))
    }

    @Test func `The last of two notes is slowed too`() {
        let rules = Performer.Rules(phrase: 0, high: 0, contrast: 0, ritard: 1)
        let played = rules.perform(Performer.Sheet(Self.run([48, 48], every: 0.5)))
        #expect(played[1].start > 0.5)
        #expect(abs((played[1].held - 1.25 * (played[1].start - played[0].start)).underlying) < 1e-12)
    }

    @Test func `A sheet with no notes is performed as none`() {
        #expect(Performer.Rules().perform(Performer.Sheet()).isEmpty)
    }

    @Test func `A thump keeps its strength and its time where a pitch would not`() {
        let rules = Performer.Rules(phrase: 0, high: 1, contrast: 1, ritard: 0)
        let thumps = Self.together([0, 0.2, 0.4], pitch: nil)
        #expect(rules.perform(Performer.Sheet(thumps)) == thumps)
    }

    @Test func `Duration contrast fades in from 30 ms to its deepest at 200, and is gone at 600`() {
        let rules = Performer.Rules(phrase: 0, high: 0, contrast: 1, ritard: 0)
        for (every, points) in [(0.02, 0.0), (0.03, 0), (0.115, -5.5), (0.2, -11), (0.3, -9), (0.4, -7), (0.5, -3.5), (0.6, 0), (0.65, 0)] {
            let played = rules.perform(Performer.Sheet(Self.run([48, 48], every: every)))
            #expect(abs(Self.decibels(played[0].strength, over: 0.5) - 0.075 * points) < 1e-9)
        }
    }

    @Test func `A phrase of one note is left as written, and one whose notes come together starts slowly`() {
        let rules = Performer.Rules(phrase: 1.5, high: 0, contrast: 0, ritard: 0)
        var sheet = Performer.Sheet(Self.together([0, 1]))
        let written = rules.perform(sheet)
        sheet.phrases = [0..<1]
        #expect(rules.perform(sheet) == written)
        sheet.notes = Self.together([1, 1])
        sheet.phrases = [0..<2]
        let chord = rules.perform(sheet)
        #expect(chord.allSatisfy { abs(Self.decibels($0.strength, over: 0.5) + 0.75) < 1e-9 })
        #expect(chord[0].start == 1 && chord[1].start == 1)
        #expect(chord[0].held == 0.7)
        #expect(abs(chord[1].held.underlying - 0.7 * 1.15) < 1e-12)
    }

    @Test func `A phrase that turns at its very end only quickens up to it`() {
        let rules = Performer.Rules(phrase: 1, turn: 1, high: 0, contrast: 0, ritard: 0)
        var sheet = Performer.Sheet(Self.together([0, 1, 2]))
        sheet.phrases = [0..<3]
        let played = rules.perform(sheet)
        #expect(abs(played[1].start.underlying - 1.1) < 1e-12)
        #expect(abs(played[2].start.underlying - 2.125) < 1e-12)
        #expect(abs(played[2].held.underlying - 0.7 * 1.2) < 1e-12)
        #expect(played[2].strength == 0.5)
    }

    @Test func `Notes that all come together are not slowed at the end`() {
        let rules = Performer.Rules(phrase: 0, high: 0, contrast: 0, ritard: 1)
        let chord = Self.together([1, 1, 1])
        #expect(rules.perform(Performer.Sheet(chord)) == chord)
    }

    @Test func `One note alone is not slowed at the end`() {
        let rules = Performer.Rules(phrase: 0, high: 0, contrast: 0, ritard: 1)
        #expect(rules.perform(Performer.Sheet(Self.together([1]))) == Self.together([1]))
    }
}
