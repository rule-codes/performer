import Foundation
import Performer
import Testing

enum `Performer Tests` {}

extension `Performer Tests` {
    @Suite struct Pluck {}
    @Suite struct Stop {}
    @Suite struct Bassist {}

    struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return z ^ (z >> 31)
        }
    }
}

extension `Performer Tests`.Pluck {
    @Test func `The tip starts clear of the string, has carried it the depth by the note, and only then lifts`() {
        let pluck = Performer.Pluck(at: 2, depth: 0.004, rest: -0.001, radius: 0.007)
        let start = pluck.centre(at: 2 - Performer.Pluck.lead)
        #expect(start.across == -Performer.Pluck.beside)
        #expect(start.up == -0.001 + Performer.Pluck.ride)
        let note = pluck.centre(at: 2)
        let ride = Performer.Pluck.ride.underlying
        let touch = -(0.007 * 0.007 - ride * ride).squareRoot()
        #expect(abs(note.across.underlying - (touch + 0.004)) < 1e-12)
        #expect(note.up == start.up)
        #expect(pluck.centre(at: 2.01).up > note.up + 0.009)
        #expect(pluck.near(at: 1.95) && !pluck.near(at: 1.93) && !pluck.near(at: 2.07))
    }

    @Test func `The tip comes to rest against the string before it draws it`() {
        let pluck = Performer.Pluck(at: 2, depth: 0.004, rest: -0.001, radius: 0.007)
        let touch = pluck.time - Performer.Pluck.lead + Performer.Pluck.approach
        let centre = pluck.centre(at: touch)
        let reach =
            ((centre.up - (-0.001)).underlying * (centre.up - (-0.001)).underlying
            + centre.across.underlying * centre.across.underlying).squareRoot()
        #expect(abs(reach - 0.007) < 1e-12)
        #expect(pluck.speed(at: touch).across == .zero)
        #expect(pluck.speed(at: touch + 0.004).across > .zero)
    }

    @Test func `Every strength over none draws the string, a harder note further, the second string of a course too`() {
        let lute = Instrument.Lute()
        func drawn(_ strength: Double) -> [Double] {
            let player = Performer.Lutenist([.init(at: 1, pitch: Pitch(semitones: 31), strength: strength, held: 0.3)], on: lute)
            return player.hands.plucks.compactMap(\.first).map { pluck in
                let touch = pluck.time - Performer.Pluck.lead + Performer.Pluck.approach
                let end = pluck.time - Performer.Pluck.hold
                return (pluck.centre(at: end).across - pluck.centre(at: touch).across).underlying
            }
        }
        let draws = [0.05, 0.1, 0.2, 0.27, 0.34, 0.5, 1].map(drawn)
        for (soft, hard) in zip(draws, draws.dropFirst()) {
            #expect(soft.count == 2 && hard.count == 2)
            #expect(zip(soft, hard).allSatisfy { $0 > 0 && $0 < $1 })
        }
        #expect(abs(draws[0][0] - 0.05 * Performer.Lutenist.depth.underlying) < 1e-12)
    }

    @Test func `The tip's speed is the slope of its path`() {
        let pluck = Performer.Pluck(at: 2, depth: 0.004, radius: 0.007)
        for time in [1.945, 1.96, 1.975, 1.99, 1.999, 2.003, 2.03] {
            let before = pluck.centre(at: Time.Duration.seconds(time - 1e-6))
            let after = pluck.centre(at: Time.Duration.seconds(time + 1e-6))
            let speed = pluck.speed(at: Time.Duration.seconds(time))
            #expect(abs(speed.across.underlying - (after.across - before.across).underlying / 2e-6) < 1e-6)
            #expect(abs(speed.up.underlying - (after.up - before.up).underlying / 2e-6) < 1e-6)
        }
    }
}

extension `Performer Tests`.Stop {
    static func stop(_ kind: Performer.Stop.Kind) -> Performer.Stop {
        Performer.Stop(
            kind,
            arrive: 0.91,
            release: 1.4,
            leave: 1.7,
            tip: Instrument.Contrabass().fingertip(at: 0.3, centre: .zero),
            flat: Instrument.Contrabass.flat(at: 0.3, centre: .zero),
            pressed: Instrument.Contrabass.pressed(at: 0.3),
            touch: Performer.Bassist.touch,
            laid: Instrument.Contrabass().laid(at: 0.3, on: 3)
        )
    }

    @Test func `A pressing finger is down on its tip before the note, lies flat after its release, and then leaves`() {
        let stop = Self.stop(.pressed)
        #expect(!stop.near(at: 0.9))
        #expect(abs((stop.height(at: 1.0) - stop.pressed).underlying) < 1e-12)
        #expect(stop.finger(at: 1.2).width == stop.tip.width)
        #expect(stop.finger(at: 1.2).speed.up == 0)
        let lying = stop.finger(at: 1.5)
        #expect(lying.centre.up == stop.touch)
        #expect(lying.width == stop.flat.width)
        #expect(abs((lying.creep - stop.flat.creep).underlying) < 1e-12)
        #expect(stop.height(at: 1.73) == Performer.Stop.hover)
        #expect(!stop.near(at: 1.74))
    }

    @Test func `A finger that only ends an open note stays away until the note is over`() {
        let stop = Self.stop(.ending)
        #expect(!stop.near(at: 1.39))
        #expect(stop.near(at: 1.41))
        #expect(stop.finger(at: 1.45).centre.up == stop.touch)
        #expect(stop.finger(at: 1.41).width == stop.flat.width)
    }

    @Test func `A muting finger lies on the string from before the note`() {
        let stop = Self.stop(.muting)
        #expect(stop.finger(at: 1.0).centre.up == stop.touch)
        #expect(stop.relaxed(at: 0.95) == 1)
    }

    @Test func `A finger that lies on the string takes its weight off at no speed, and only then lifts away`() {
        var stop = Self.stop(.pressed)
        stop.lift = 0.1
        let resting = stop.tip.radius
        #expect(stop.height(at: 1.7) == stop.touch)
        #expect(abs((stop.height(at: 1.8) - resting).underlying) < 1e-12)
        #expect(abs(stop.finger(at: 1.8).speed.up.underlying) < 1e-6)
        #expect(stop.finger(at: 1.75).speed.up > .zero)
        #expect(stop.near(at: 1.82) && !stop.near(at: 1.84))
        #expect(stop.height(at: 1.83) == Performer.Stop.hover)
    }

    @Test func `A finger that ends an open note comes to rest on the string at no speed before it lies on it`() {
        let stop = Self.stop(.ending)
        let half = Performer.Stop.pace.relax / 2
        #expect(abs((stop.height(at: stop.release + half) - stop.tip.radius).underlying) < 1e-12)
        #expect(abs(stop.finger(at: stop.release + half).speed.up.underlying) < 1e-6)
    }

    @Test func `A note rings into the next on its string; one held out in time is lifted off before the next comes`() {
        let low = Frequency.hertz(55.0)
        let lift = Performer.Stop.periods / 55
        func near(_ time: Time.Duration.Value<Double>, _ wanted: Double) -> Bool {
            abs(time.underlying - wanted) < 1e-12
        }
        let into = Performer.Stop.ending(start: 1, held: 0.6, next: 1.3, frequency: low, lead: 0.09, tail: 1)
        #expect(near(into.release, 1.3) && near(into.leave, 1.3) && into.lift == .zero)
        let out = Performer.Stop.ending(start: 1, held: 0.2, next: 2, frequency: low, lead: 0.09, tail: 1)
        #expect(near(out.release, 1.2) && near(out.lift, lift) && near(out.leave, 2 - 0.09 - lift))
        let last = Performer.Stop.ending(start: 1, held: 0.2, next: nil, frequency: low, lead: 0.09, tail: 1)
        #expect(near(last.release, 1.2) && near(last.leave, 2.2) && near(last.lift, lift))
    }

    @Test func `A finger's speed is the slope of its height`() {
        let stop = Self.stop(.pressed)
        for time in [0.93, 0.95, 1.41, 1.43, 1.71] {
            let time = Time.Duration.seconds(time)
            let slope = (stop.height(at: time + 1e-5) - stop.height(at: time - 1e-5)).underlying / 2e-5
            #expect(abs(stop.finger(at: time).speed.up.underlying - slope) < 1e-9)
            #expect(slope != 0)
        }
    }
}

extension `Performer Tests`.Bassist {
    /// The double bass reference note, played on `bass`: one stopped note at 0.1 s, every sample at 96 kHz.
    static func note(on bass: Instrument.Contrabass) -> [Double] {
        let interval = 1 / 96_000.0
        var generator = `Performer Tests`.Seeded(state: 7)
        var sounding = bass.sounding(heard: 6, every: Time.Duration.seconds(interval), using: &generator)
        let player = Performer.Bassist(
            [.init(at: 0.1, pitch: Pitch(semitones: 24), strength: 0.79, held: 0.6)],
            on: bass
        )
        return (0..<Int(0.21 / interval)).map { step in
            player.play(&sounding, at: Time.Duration.seconds(Double(step) * interval))
            sounding.advance()
            return sounding.heard.reduce(0, +)
        }
    }

    /// The hands make no sound before the note that is heard against it: the loudest 5 ms before the note is at least
    /// 30 dB under the note's first 100 ms. Both are measured on the change from sample to sample, which leaves out
    /// the slow push of the drawn string on the bridge, below what is heard. Fingers that met the string at speed and
    /// knocked it on the board sounded 27 dB under the note, from 0.035 s.
    @Test(arguments: [Instrument.Contrabass(), Instrument.Contrabass(ringing: .physical)])
    func `The note starts at its time`(bass: Instrument.Contrabass) {
        let samples = Self.note(on: bass)
        let change = zip(samples.dropFirst(), samples).map { $0 - $1 }
        func level(_ from: Double, _ to: Double) -> Double {
            let slice = change[Int(from * 96_000)..<Int(to * 96_000)]
            return (slice.map { $0 * $0 }.reduce(0, +) / Double(slice.count)).squareRoot()
        }
        let note = level(0.1, 0.2)
        let before = stride(from: 0.0, to: 0.095, by: 0.005).map { level($0, $0 + 0.005) }.max() ?? 0
        #expect(note > 0)
        #expect(20 * log10(before / note) < -30, "loudest before the note: \(20 * log10(before / note)) dB")
    }

    @Test
    func `A stopped note lets go within a few thousandths of a second of its time, and dies when its length is up`() {
        let interval = 1 / 96_000.0
        let bass = Instrument.Contrabass()
        var generator = `Performer Tests`.Seeded(state: 7)
        var sounding = bass.sounding(heard: 1, every: Time.Duration.seconds(interval), using: &generator)
        let player = Performer.Bassist(
            [.init(at: 0.12, pitch: Pitch(semitones: 36), strength: 0.8, held: 0.12)],
            on: bass
        )
        let point = Int((bass.length - Performer.Bassist.hand) / sounding.strings[3].spacing)
        var pulled = 0.0
        var freed = -1.0
        var ringing = 0.0
        var after = 0.0
        (0..<Int(0.42 / interval)).forEach { step in
            let time = Double(step) * interval
            player.play(&sounding, at: Time.Duration.seconds(time))
            sounding.advance()
            let across = sounding.strings[3].shape[point].across.underlying
            if time < 0.12 { pulled = max(pulled, across) }
            if freed < 0, time > 0.1, across < pulled / 2 { freed = time }
            if time > 0.14, time < 0.22 { ringing = max(ringing, abs(sounding.heard[0])) }
            if time > 0.36 { after = max(after, abs(sounding.heard[0])) }
        }
        #expect(pulled > 0.001)
        #expect(freed > 0.12 && freed < 0.13)
        #expect(ringing > 0)
        #expect(after < ringing / 4)
    }

    @Test func `Notes go to the highest string that reaches them, and a thump to the top string`() {
        let bass = Instrument.Contrabass()
        var generator = `Performer Tests`.Seeded(state: 7)
        var sounding = bass.sounding(heard: 1, every: 1 / 96_000.0, using: &generator)
        let player = Performer.Bassist(
            [
                .init(at: 1, pitch: Pitch(semitones: 24), strength: 0.5, held: 0.3),
                .init(at: 2, pitch: Pitch(semitones: 31), strength: 0.5, held: 0.3),
                .init(at: 3, pitch: nil, strength: 0.5, held: 0.1),
            ],
            on: bass
        )
        func plucked(at time: Time.Duration.Value<Double>) -> [Bool] {
            player.play(&sounding, at: time)
            return sounding.strings.map { string in
                string.fingers.contains { $0.place > bass.length / 2 && $0.centre.up < 0.02 }
            }
        }
        #expect(plucked(at: 0.99) == [false, true, false, false])
        #expect(plucked(at: 1.99) == [false, false, false, true])
        #expect(plucked(at: 2.99) == [false, false, false, true])
        #expect(plucked(at: 1.5) == [false, false, false, false])
    }
}

extension `Performer Tests`.Bassist {
    @Test func `Strings the hands are away from sound the same with no fingers as with fingers held away`() {
        let interval = 1 / 96_000.0
        let bass = Instrument.Contrabass()
        var generator = `Performer Tests`.Seeded(state: 7)
        var bare = bass.sounding(heard: 1, every: Time.Duration.seconds(interval), using: &generator)
        var held = bare
        let player = Performer.Bassist(
            [.init(at: 0.06, pitch: Pitch(semitones: 36), strength: 0.8, held: 0.1)],
            on: bass
        )
        let away = (0..<3).map { _ in bass.fingertip(at: Performer.Bassist.lying, centre: .init(up: 0.05)) }
        var apart = 0.0
        var loudest = 0.0
        (0..<Int(0.2 / interval)).forEach { step in
            let time = Time.Duration.seconds(Double(step) * interval)
            player.play(&bare, at: time)
            player.play(&held, at: time)
            for index in held.strings.indices where held.strings[index].fingers.isEmpty {
                held.strings[index].fingers = away
            }
            bare.advance()
            held.advance()
            loudest = max(loudest, abs(held.heard[0]))
            apart = max(apart, abs(bare.heard[0] - held.heard[0]))
        }
        #expect(loudest > 0)
        #expect(apart <= loudest * 1e-12)
    }
}

extension `Performer Tests` {
    @Suite struct Lutenist {}
}

extension `Performer Tests`.Lutenist {
    @Test func `A note goes to the highest course that reaches it, and both strings of that course are plucked`() {
        let lute = Instrument.Lute()
        var sounding = lute.sounding(
            on: `Performer Tests`.Reference.resonance,
            heard: [Vector(x: 0, y: 0, z: 1)],
            every: 1 / 96_000.0
        )
        let player = Performer.Lutenist(
            [
                .init(at: 1, pitch: Pitch(semitones: 31), strength: 0.5, held: 0.3),
                .init(at: 2, pitch: Pitch(semitones: 47), strength: 0.5, held: 0.3),
            ],
            on: lute
        )
        func plucked(at time: Time.Duration.Value<Double>) -> [Int] {
            player.play(&sounding, at: time)
            return sounding.strings.indices.filter { string in
                sounding.strings[string].fingers.contains { $0.place > lute.length / 2 && $0.centre.up < 0.02 }
            }
        }
        let low = lute.strung.indices.filter { lute.strung[$0].course == 0 }
        let third = lute.strung.indices.filter { lute.strung[$0].course == 3 }
        #expect(low.count == 2 && third.count == 2)
        #expect(plucked(at: 0.99) == low)
        #expect(plucked(at: 1.99) == third)
        #expect(plucked(at: 1.5).isEmpty)
    }

    @Test func `A note rings until the next on its course is plucked, whose finger comes down as it is`() {
        let lute = Instrument.Lute()
        let player = Performer.Lutenist(
            [
                .init(at: 1, pitch: Pitch(semitones: 56), strength: 0.5, held: 0.8),
                .init(at: 1.15, pitch: Pitch(semitones: 58), strength: 0.5, held: 0.8),
            ],
            on: lute
        )
        let top = lute.strung.indices.filter { lute.strung[$0].course == lute.courses.endIndex - 1 }
        for string in top {
            let stops = player.hands.stops[string]
            #expect(stops.count == 2)
            #expect(stops[0].release == 1.15 && stops[0].leave == 1.15 && stops[0].lift == .zero)
            #expect(stops[1].arrive == 1.15 - Performer.Stop.pace.onto && stops[1].down == Performer.Stop.pace.onto)
            #expect(stops[1].lift > .zero)
        }
        var sounding = lute.sounding(
            on: `Performer Tests`.Reference.resonance,
            heard: [Vector(x: 0, y: 0, z: 1)],
            every: 1 / 96_000.0
        )
        player.play(&sounding, at: 0.95)
        #expect(top.allSatisfy { sounding.strings[$0].fingers.count == 2 })
        #expect(
            sounding.strings.indices.filter { !top.contains($0) }.allSatisfy { sounding.strings[$0].fingers.isEmpty }
        )
    }
}
