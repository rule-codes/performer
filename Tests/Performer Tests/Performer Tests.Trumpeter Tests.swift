import Foundation
import Performer
import Random
import Rational
import Signal
import Testing

extension `Performer Tests` {
    @Suite struct Trumpeter {}
}

extension `Performer Tests`.Trumpeter {
    static let rate = 48_000.0

    static func heard(_ notes: [Performer.Note], lasting: Double) throws -> [Double] {
        var generator = Random.Splitmix64(seed: 7)
        return try Performer.Trumpeter(notes, on: Instrument.Trumpet()).heard(
            lasting: Time.Duration.seconds(lasting),
            every: Time.Duration.seconds(1 / (2 * rate)),
            keeping: 2,
            using: &generator
        )
    }

    static func level(_ sound: [Double], _ from: Double, _ to: Double) -> Double {
        let slice = sound[Int(from * rate)..<Int(to * rate)]
        return 10 * log10(slice.reduce(0) { $0 + $1 * $1 } / Double(slice.count) + 1e-30)
    }

    static func cents(_ sound: [Double], near pitch: Pitch, _ from: Int, _ to: Int) throws -> Double? {
        try Signal(rate: Rate(Integer(48_000)), channels: [sound]).intonation(
            of: pitch.frequency().underlying,
            from: Rational(numerator: Integer(from), denominator: 1_000),
            to: Rational(numerator: Integer(to), denominator: 1_000),
            every: Rational(numerator: Integer(5), denominator: 1_000)
        ).median
    }

    @Test func `A call of short notes and a long one sounds every note at its time, in tune, with silence between`() throws {
        let low = Pitch(.g, octave: 4)
        let high = Pitch(.c, octave: 5)
        let sound = try Self.heard(
            [
                .init(at: 0.1, pitch: low, strength: 0.6, held: 0.12),
                .init(at: 0.3, pitch: low, strength: 0.6, held: 0.12),
                .init(at: 0.5, pitch: low, strength: 0.6, held: 0.12),
                .init(at: 0.7, pitch: high, strength: 0.7, held: 0.5),
            ],
            lasting: 1.6
        )
        #expect(sound.count == 76_800)
        #expect(sound[0..<4_000].allSatisfy { $0.magnitude < 1e-9 })
        let held = Self.level(sound, 0.9, 1.1)
        for start in [0.1, 0.3, 0.5, 0.7] {
            let note = Self.level(sound, start + 0.05, start + 0.1)
            #expect(note > held - 12, "the note at \(start) is \(note) dB against \(held)")
            #expect(Self.level(sound, start - 0.03, start - 0.018) < held - 15, "the note at \(start) is not parted from the one before")
        }
        for start in [100, 300, 500] {
            let cents = try #require(try Self.cents(sound, near: low, start + 50, start + 115))
            #expect(cents.magnitude < 20, "the note at \(start) ms is \(cents) cents off")
        }
        let cents = try #require(try Self.cents(sound, near: high, 850, 1_180))
        #expect(cents.magnitude < 8, "\(cents)")
        #expect(Self.level(sound, 1.4, 1.6) < held - 40)
    }

    @Test func `One breath at a time: a note ends before the next, and a slurred one runs into it`() {
        let first = Performer.Note(at: 0, pitch: Pitch(.g, octave: 4), strength: 0.5, held: 1)
        let second = Performer.Note(at: 0.5, pitch: Pitch(.a, octave: 4), strength: 0.5, held: 1)
        let parted = Performer.Trumpeter([second, first], on: Instrument.Trumpet()).breaths
        #expect(parted.count == 2)
        #expect(parted[0].end < parted[1].start)
        #expect(parted[0].tongue == .struck)
        let tied = Performer.Trumpeter([first, second.slurred()], on: Instrument.Trumpet()).breaths
        #expect(tied[0].end == tied[1].start)
        #expect(tied[1].tongue == .slurred)
    }

    @Test func `A swell grows in the middle of the note, and a strong note is louder than a weak one`() throws {
        let note = Performer.Note(at: 0.05, pitch: Pitch(.g, octave: 4), strength: 0.3, held: 0.6)
        let plain = try Self.heard([note], lasting: 0.7)
        let swollen = try Self.heard([note.swell(0.4)], lasting: 0.7)
        let strong = try Self.heard([note.strength(0.8)], lasting: 0.7)
        #expect(Self.level(swollen, 0.3, 0.4) > Self.level(plain, 0.3, 0.4) + 4)
        #expect(Self.level(strong, 0.3, 0.4) > Self.level(plain, 0.3, 0.4) + 8)
    }
}
