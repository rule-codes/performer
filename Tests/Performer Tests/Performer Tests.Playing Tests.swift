import Performer
import Testing

extension `Performer Tests` {
    @Suite struct Playing {}
    @Suite struct Timpanist {}
}

extension `Performer Tests`.Playing {
    /// The part rendered in one call is the same, sample for sample, as the same performance stepped by hand the way
    /// the reference renders step it. Kept every second step it is low-passed first: a plucked bass note holds next
    /// to nothing above half the kept rate, so it stays within a hundredth of its peak of the steps themselves, at
    /// the same times.
    @Test func `A part heard in one call equals the same performance stepped by hand`() {
        let bass = Instrument.Contrabass()
        let interval = 1 / 96_000.0
        let player = Performer.Bassist([.init(at: 0.02, pitch: Pitch(semitones: 24), strength: 0.79, held: 0.05)], on: bass)
        var first = `Performer Tests`.Seeded(state: 7)
        var second = `Performer Tests`.Seeded(state: 7)
        var third = `Performer Tests`.Seeded(state: 7)
        let heard = player.heard(
            on: bass.sounding(heard: 2, every: Time.Duration.seconds(interval), using: &first),
            lasting: 0.1
        )
        let halved = player.heard(
            on: bass.sounding(heard: 2, every: Time.Duration.seconds(interval), using: &third),
            lasting: 0.1,
            keeping: 2
        )
        var sounding = bass.sounding(heard: 2, every: Time.Duration.seconds(interval), using: &second)
        var stepped: [[Double]] = [[], []]
        (0..<Int((0.1 / interval).rounded())).forEach { step in
            player.play(&sounding, at: Time.Duration.seconds(Double(step) * interval))
            sounding.advance()
            stepped[0].append(sounding.heard[0])
            stepped[1].append(sounding.heard[1])
        }
        #expect(heard == stepped)
        #expect(halved[0].count == 4_800)
        let peak = stepped[0].map(\.magnitude).max() ?? 0
        #expect(peak > 0)
        // The last 64 kept values are left out: there the low-pass meets the silence after the performance.
        let apart = halved[0].indices.dropLast(64).map { (halved[0][$0] - stepped[0][2 * $0]).magnitude }.max() ?? 0
        #expect(apart < 0.01 * peak, "kept every second step: \(apart / peak) of the peak apart")
    }
}

extension `Performer Tests`.Timpanist {
    @Test func `Each pitch gets the drum whose usual range centres nearest it`() {
        func inches(_ pitch: Pitch) -> Double {
            (2 * Performer.Timpanist.radius(for: pitch).underlying / 0.0254 * 1_000).rounded() / 1_000
        }
        #expect(inches(Pitch(.d, octave: 2)) == 32)
        #expect(inches(Pitch(.g, octave: 2)) == 32)
        #expect(inches(Pitch(.a, octave: 2)) == 29)
        #expect(inches(Pitch(.d, octave: 3)) == 26)
        #expect(inches(Pitch(.g, octave: 3)) == 23)
        #expect(inches(Pitch(.c, octave: 1)) == 32)
        #expect(inches(Pitch(.c, octave: 5)) == 23)
    }

    @Test func `Strength spans 0.5 to 5 metres a second, evenly in decibels`() {
        #expect(abs(Performer.Timpanist.speed(0).underlying - 0.5) < 1e-12)
        #expect(abs(Performer.Timpanist.speed(1).underlying - 5) < 1e-12)
        #expect(abs(Performer.Timpanist.speed(0.5).underlying - 0.5 * 10.0.squareRoot()) < 1e-12)
        #expect(Performer.Timpanist.speed(2) == Performer.Timpanist.speed(1))
    }

    @Test func `One drum for each pitch, tuned to it, with its strokes in time order`() {
        let notes: [Performer.Note] = [
            .init(at: 0.5, pitch: Pitch(.a, octave: 2), strength: 0.5, held: 0),
            .init(at: 0.1, pitch: Pitch(.d, octave: 3), strength: 0.6, held: 0),
            .init(at: 0.3, pitch: Pitch(.d, octave: 3), strength: 0.4, held: 0),
            .init(at: 0.4, pitch: nil, strength: 0.4, held: 0),
        ]
        let player = Performer.Timpanist(notes)
        #expect(player.drums.count == 2)
        #expect(abs(player.drums[0].principal.underlying - Pitch(.d, octave: 3).frequency().underlying) < 1e-9)
        #expect(abs(player.drums[1].principal.underlying - 110) < 1e-9)
        #expect(player.strokes[0].map(\.time) == [0.1, 0.3])
        #expect(player.strokes[1].map(\.time) == [0.5])
    }

    /// Nothing is heard before the stroke, the head rings after it, and a harder stroke is louder.
    @Test func `The drum is silent before its stroke and louder for a harder one`() {
        func loudest(_ strength: Double) -> (before: Double, after: Double) {
            var generator = `Performer Tests`.Seeded(state: 3)
            let player = Performer.Timpanist([.init(at: 0.05, pitch: Pitch(.a, octave: 2), strength: strength, held: 0)])
            let heard = player.heard(lasting: 0.15, every: Time.Duration.seconds(1 / 48_000.0), below: 1_500, using: &generator)
            #expect(heard.count == 2)
            let split = 2_400
            return (
                heard.map { $0.prefix(split).map(abs).max() ?? 0 }.max() ?? 0,
                heard.map { $0.dropFirst(split).map(abs).max() ?? 0 }.max() ?? 0
            )
        }
        let soft = loudest(0.2)
        let hard = loudest(0.9)
        #expect(soft.before == 0 && hard.before == 0)
        #expect(soft.after > 0)
        #expect(hard.after > 2 * soft.after)
    }
}
