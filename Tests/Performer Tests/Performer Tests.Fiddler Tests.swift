import Foundation
import Performer
import Testing

extension `Performer Tests` {
    @Suite struct Fiddler {}
}

extension `Performer Tests`.Fiddler {
    static let interval = 1 / 96_000.0

    static func note(_ start: Double, _ semitones: Int, held: Double, strength: Double = 0.5) -> Performer.Note {
        .init(
            at: Time.Duration.seconds(start),
            pitch: Pitch(semitones: semitones),
            strength: strength,
            held: Time.Duration.seconds(held)
        )
    }

    @Test func `A chord spreads over the strings, and a line stays on one`() {
        // G3, D4 and B4 together on the violin: each on its own string.
        let chord = Performer.Violinist(
            [Self.note(0, 43, held: 1), Self.note(0, 50, held: 1), Self.note(0, 59, held: 1)],
            on: .init()
        )
        #expect(chord.strokes.filter { !$0.isEmpty }.count == 3)
        // A4 B4 C5 D5 one after another: all on the A string.
        let line = Performer.Violinist(
            [
                Self.note(0, 57, held: 0.3), Self.note(0.3, 59, held: 0.3), Self.note(0.6, 60, held: 0.3),
                Self.note(0.9, 62, held: 0.3),
            ],
            on: .init()
        )
        #expect(line.strokes[2].count == 4)
        #expect(line.stops[2].count == 3)
    }

    @Test func `Each new onset turns the bow; notes together go the same way`() {
        let player = Performer.Cellist(
            [Self.note(0, 36, held: 1), Self.note(0, 43, held: 1), Self.note(1, 45, held: 1)],
            on: .init()
        )
        let strokes = player.strokes.flatMap { $0 }.sorted { $0.start < $1.start }
        #expect(strokes.count == 3)
        let first = strokes[0].speed.underlying
        let second = strokes[1].speed.underlying
        let third = strokes[2].speed.underlying
        #expect(first * second > 0)
        #expect(first * third < 0)
    }

    @Test func `A stroke comes down still, draws, and lifts off while still moving`() {
        let stroke = Performer.Stroke(
            start: 1,
            end: 2,
            place: 0.3,
            speed: Velocity.amount(0.2),
            force: Force.newtons(0.5)
        )
        #expect(stroke.bow(at: 0.98) == nil)
        let landed = stroke.bow(at: 1)!
        #expect(landed.speed == .zero && abs(landed.force.underlying - 0.5) < 1e-12)
        let drawn = stroke.bow(at: 1.5)!
        #expect(abs(drawn.speed.underlying - 0.2) < 1e-12 && abs(drawn.force.underlying - 0.5) < 1e-12)
        let off = stroke.bow(at: 2)!
        #expect(off.force == .zero && abs(off.speed.underlying - 0.2) < 1e-12)
        #expect(stroke.bow(at: 2.04) == nil)
    }

    /// What a performance gives one direction, and the seconds of computing each second of it took.
    static func render<Fiddle: Instrument.Bowed>(
        _ player: Performer.Fiddler<Fiddle>,
        seconds: Double
    ) -> (samples: [Double], cost: Double) {
        var generator = `Performer Tests`.Seeded(state: 7)
        var sounding = player.instrument.sounding(heard: 1, every: Time.Duration.seconds(interval), using: &generator)
        let total = Int(seconds / interval)
        var samples = [Double](repeating: 0, count: total)
        let clock = ContinuousClock()
        let began = clock.now
        samples.indices.forEach { step in
            player.play(&sounding, at: Time.Duration.seconds(Double(step) * interval))
            sounding.advance()
            samples[step] = sounding.heard[0]
        }
        let took = clock.now - began
        let spent = Double(took.components.seconds) + Double(took.components.attoseconds) * 1e-18
        return (samples, spent / seconds)
    }

    /// The pitch heard between `from` and `to` seconds, by autocorrelation, near `expected`.
    static func pitch(_ samples: [Double], from: Double, to: Double, near expected: Double) -> Double {
        let piece = Array(samples[Int(from / interval)..<Int(to / interval)])
        let low = Int(1 / (expected * 1.06) / interval)
        let high = Int(1 / (expected / 1.06) / interval)
        var best = low
        var bestScore = -Double.infinity
        (low...high).forEach { lag in
            var score = 0.0
            piece.indices.dropLast(lag).forEach { index in score += piece[index] * piece[index + lag] }
            if score > bestScore {
                bestScore = score
                best = lag
            }
        }
        return 1 / (Double(best) * interval)
    }

    @Test(.enabled(if: `Performer Tests`.optimized))
    func `A violinist plays a line, and a held note sounds its pitch`() {
        let notes = [
            Self.note(0.05, 57, held: 0.4), Self.note(0.45, 59, held: 0.4),
            Self.note(0.85, 60, held: 0.8, strength: 0.8),
        ]
        let played = Self.render(Performer.Violinist(notes, on: .init()), seconds: 2)
        print("violin cost \(played.cost) s per s; peak \(played.samples.map(\.magnitude).max() ?? 0)")
        #expect(played.samples.allSatisfy { $0.isFinite })
        let c5 = Pitch(semitones: 60).frequency(in: .standard).underlying
        let heard = Self.pitch(played.samples, from: 1.1, to: 1.6, near: c5)
        #expect(abs(1_200 * log2(heard / c5)) < 25, "C5 heard at \(heard) Hz")
    }

    @Test(.enabled(if: `Performer Tests`.optimized))
    func `A cellist holds a chord on three strings`() {
        let notes = [Self.note(0.05, 36, held: 1.5), Self.note(0.05, 43, held: 1.5), Self.note(0.05, 52, held: 1.5)]
        let played = Self.render(Performer.Cellist(notes, on: .init()), seconds: 2)
        print("cello cost \(played.cost) s per s; peak \(played.samples.map(\.magnitude).max() ?? 0)")
        #expect(played.samples.allSatisfy { $0.isFinite })
        #expect(played.samples.suffix(48_000).contains { $0 != 0 })
    }
}

extension `Performer Tests`.Fiddler {
    /// A line of three notes on the violin's A string: A4, B4 and C5, each half a second.
    static func line(_ change: (Int, Performer.Note) -> Performer.Note = { $1 }) -> [Performer.Note] {
        [57, 59, 60].enumerated().map { index, semitones in
            change(index, Self.note(0.1 + 0.5 * Double(index), semitones, held: 0.5))
        }
    }

    @Test func `A note plays as before unless it asks for vibrato, a slur or a swell`() {
        let plain = Performer.Violinist(Self.line(), on: .init())
        let asked = Performer.Violinist(
            Self.line { $1.vibrato(Performer.Violinist.vibrato.cents).slurred(.separate).swell(0) },
            on: .init()
        )
        #expect(plain.strokes == asked.strokes)
        #expect(plain.strokes[2].allSatisfy { $0.swell == nil && $0.from == nil && !$0.into })
    }

    @Test func `A note with no vibrato keeps its finger still`() {
        var generator = `Performer Tests`.Seeded(state: 7)
        let violin = Instrument.Violin()
        var sounding = violin.sounding(heard: 1, every: Time.Duration.seconds(Self.interval), using: &generator)
        let still = Performer.Violinist(Self.line { $1.vibrato(0) }, on: violin)
        let trembling = Performer.Violinist(Self.line(), on: violin)
        var places: (still: Set<Double>, trembling: Set<Double>) = ([], [])
        for time in stride(from: 0.75, to: 0.95, by: 0.005) {
            still.play(&sounding, at: Time.Duration.seconds(time))
            places.still.formUnion(sounding.strings[2].fingers.map(\.place.underlying))
            trembling.play(&sounding, at: Time.Duration.seconds(time))
            places.trembling.formUnion(sounding.strings[2].fingers.map(\.place.underlying))
        }
        #expect(places.still.count <= 2)
        #expect(places.trembling.count > 10)
    }

    @Test func `A slurred note carries on in the bow of the one before, without lifting or turning it`() {
        let slurred = Performer.Violinist(Self.line { $0 > 0 ? $1.slurred() : $1 }, on: .init())
        let strokes = slurred.strokes[2]
        #expect(strokes.count == 3)
        #expect(strokes.dropLast().allSatisfy { $0.into })
        #expect(strokes.dropFirst().allSatisfy { $0.from != nil })
        #expect(Set(strokes.map { $0.speed.underlying > 0 }).count == 1)
        for (before, after) in zip(strokes, strokes.dropFirst()) {
            let leaving = before.bow(at: before.end - Time.Duration.seconds(1e-9))!
            let taking = after.bow(at: after.start)!
            #expect(abs((leaving.force - taking.force).underlying) < 1e-6)
            #expect(abs((leaving.speed - taking.speed).underlying) < 1e-6)
            for time in stride(from: after.start.underlying - 0.05, to: after.start.underlying + 0.05, by: 0.002) {
                let at = Time.Duration.seconds(time)
                let bow = (after.near(at: at) ? after : before).bow(at: at)!
                #expect(bow.force.underlying > 0.5 * min(before.force.underlying, after.force.underlying))
            }
        }
        // Played apart, each note lifts the bow and turns it.
        let apart = Performer.Violinist(Self.line(), on: .init()).strokes[2]
        #expect(apart[0].bow(at: apart[1].start - Time.Duration.seconds(0.009))!.force.underlying < 1e-3)
        #expect(apart[0].speed.underlying * apart[1].speed.underlying < 0)
    }

    @Test func `A swelling note's bow grows to its crest at the middle and falls back, at the same share of the force`() {
        let swelled = Performer.Violinist([Self.note(0.1, 57, held: 1, strength: 0.3).swell(0.5)], on: .init())
        let stroke = swelled.strokes[2][0]
        guard let swell = stroke.swell else {
            Issue.record("no swell")
            return
        }
        let fast =
            Performer.Violinist.speed.slow + (Performer.Violinist.speed.fast - Performer.Violinist.speed.slow) * 0.8
        #expect(abs(abs(swell.speed.underlying) - fast) < 1e-12)
        let middle = stroke.bow(at: Time.Duration.seconds(0.6))!
        #expect(abs((middle.speed - swell.speed).underlying) < 1e-9)
        #expect(abs((middle.force - swell.force).underlying) < 1e-9)
        let early = stroke.bow(at: Time.Duration.seconds(0.2))!
        #expect(abs(early.speed.underlying) < abs(middle.speed.underlying))
        #expect(
            abs(middle.force.underlying / middle.speed.underlying - stroke.force.underlying / stroke.speed.underlying)
                < 1e-9
        )
    }

    @Test func `The rules keep each note's vibrato, slur and swell`() {
        let written = Self.line { $0 == 1 ? $1.vibrato(0).slurred().swell(0.2) : $1 }
        let played = Performer.Rules().perform(Performer.Sheet(written), drift: .none).sorted { $0.start < $1.start }
        #expect(played[1].vibrato == 0 && played[1].slurred && played[1].swell == 0.2)
        #expect(played[0].vibrato == nil && !played[0].slurred && played[0].swell == 0)
    }
}

extension `Performer Tests`.Fiddler {
    @Test(.enabled(if: `Performer Tests`.optimized))
    func `A slurred, swelling line with no vibrato renders, and its held note sounds its pitch`() {
        let notes = Self.line { index, note in
            let plain = note.vibrato(0)
            return index == 0 ? plain : index == 2 ? plain.slurred().held(0.9).swell(0.4) : plain.slurred()
        }
        let played = Self.render(Performer.Violinist(notes, on: .init()), seconds: 2)
        #expect(played.samples.allSatisfy { $0.isFinite })
        let c5 = Pitch(semitones: 60).frequency(in: .standard).underlying
        let heard = Self.pitch(played.samples, from: 1.25, to: 1.85, near: c5)
        #expect(abs(1_200 * log2(heard / c5)) < 25, "C5 heard at \(heard) Hz")
    }
}
