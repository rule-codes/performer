import Pair
import Performer
import Random
import Testing

extension `Performer Tests` {
    @Suite struct Limits {}
}

extension `Performer Tests`.Limits {
    static let bass = Instrument.Contrabass()
    static let step = Time.Duration.seconds(1.0 / 48_000)
    static let endless = Time.Duration.seconds(Double.infinity)

    static func note(_ start: Double, _ semitones: Int = 24, held: Double = 0.1) -> Performer.Note {
        .init(at: Time.Duration.seconds(start), pitch: Pitch(semitones: Integer(semitones)), strength: 0.5, held: Time.Duration.seconds(held))
    }

    static func sounding() throws -> Acoustics.String.Bridge {
        var generator = Random.Splitmix64(seed: 7)
        return try bass.sounding(heard: 2, every: step, using: &generator)
    }

    @Test func `A number is counted up to where a Double still holds every whole number`() throws {
        #expect(try Performer.counted(0x1p53) == 1 << 53)
        #expect(try Performer.counted(-0x1p53) == -(1 << 53))
        #expect(try Performer.counted(2.5) == 3)
        for beyond in [0x1p53 + 2, -0x1p53 - 2, .infinity, -.infinity, .nan] {
            #expect(throws: Performer.Error.uncountable) { try Performer.counted(beyond) }
        }
    }

    @Test func `The body of what lays itself is itself`() {
        let note = Self.note(0)
        #expect(note.body == note)
        #expect(Performer.Each([note]).body.elements == [note])
        #expect(Performer.Phrase { note }.body.content == note)
        let pair = Pair(note, Self.note(1)).body
        #expect(pair.first == note && pair.second == Self.note(1))
    }

    @Test func `A drift too short to wander keeps the beat`() {
        var generator = Random.Splitmix64(seed: 7)
        let none = Performer.Drift(count: 0, using: &generator)
        #expect(none.deviations.isEmpty)
        #expect(none.deviation(at: 3) == .zero)
        #expect(Performer.Drift(count: 1, using: &generator).deviations == [.zero])
    }

    @Test func `A drift goes evenly from each deviation to the next, and from the last to the first`() {
        var generator = Random.Splitmix64(seed: 7)
        let drift = Performer.Drift(beat: 0.5, count: 4, using: &generator)
        for (index, deviation) in drift.deviations.enumerated() {
            let next = drift.deviations[(index + 1) % 4]
            #expect(drift.deviation(at: Time.Duration.seconds(0.5 * Double(index + 8))) == deviation)
            let between = drift.deviation(at: Time.Duration.seconds(0.5 * Double(index) + 0.125)).underlying
            #expect(abs(between - (deviation.underlying * 0.75 + next.underlying * 0.25)) < 1e-15)
        }
        #expect(drift.deviation(at: -3) == drift.deviations[0])
        #expect(drift.deviation(at: Time.Duration.seconds(1e300)).underlying.isFinite)
        #expect(drift.deviation(at: Self.endless).underlying.isNaN)
    }

    @Test func `Unrest is a number at every finite time, and none at an endless one`() {
        let wander = Performer.Wander(seed: 3)
        #expect(abs(wander.value(at: 1e300, rate: 1, channel: 1)) <= 1)
        #expect(abs(wander.value(at: -1e300, rate: 1, channel: 1)) <= 1)
        #expect(wander.value(at: .infinity, rate: 1, channel: 1).isNaN)
    }

    @Test func `A length without a count of steps is refused, and no length is silence`() throws {
        let player = try Performer.Bassist([Self.note(0.01)], on: Self.bass)
        let sounding = try Self.sounding()
        #expect(throws: Performer.Error.uncountable) { try player.heard(on: sounding, lasting: Self.endless) }
        #expect(throws: Performer.Error.uncountable) { try player.heard(on: sounding, lasting: 0.01, keeping: Cardinal(UInt.max)) }
        for keep in [1, 2] as [Cardinal] {
            #expect(try player.heard(on: sounding, lasting: 0, keeping: keep) == [[], []])
            #expect(try player.heard(on: sounding, lasting: -1, keeping: keep) == [[], []])
        }
        #expect(try player.heard(on: sounding, lasting: 0.001, keeping: 0) == player.heard(on: sounding, lasting: 0.001))
        #expect(try player.heard(on: sounding, lasting: Self.step * 7, keeping: 3).map(\.count) == [3, 3])
        #expect(try player.heard(on: sounding, lasting: Self.step * 6, keeping: 3).map(\.count) == [2, 2])
    }

    @Test func `One step in as many as a Double counts can be kept, and no more`() throws {
        var generator = Random.Splitmix64(seed: 3)
        let drum = Performer.Timpanist([Self.note(0, 26)])
        let most = Cardinal(UInt(1) << 53)
        #expect(try drum.heard(lasting: 0.001, every: Self.step, keeping: most, using: &generator).map(\.count) == [1, 1])
        #expect(throws: Performer.Error.uncountable) { try drum.heard(lasting: 0.001, every: Self.step, keeping: Cardinal((UInt(1) << 53) + 1), using: &generator) }
    }

    @Test func `A player that is refused a step of no length says so`() {
        var generator = Random.Splitmix64(seed: 7)
        for step in [0, -0.01, .nan] {
            let step = Time.Duration.seconds(step)
            #expect(throws: Performer.Error.uncountable) { try Performer.Timpanist([]).heard(lasting: 1, every: step, using: &generator) }
            #expect(throws: Performer.Error.uncountable) { try Performer.Trumpeter([], on: .init()).heard(lasting: 1, every: step, using: &generator) }
        }
    }

    @Test func `A tip that does not reach down to the string is refused`() throws {
        let ride = Performer.Pluck.ride
        #expect(throws: Performer.Error.unreachable) { try Performer.Pluck(at: 1, depth: 0.004, radius: ride) }
        #expect(try Performer.Pluck(at: 1, depth: 0.004, radius: ride + 0.001).radius == ride + 0.001)
    }

    @Test func `A note the bow would never finish is refused`() {
        #expect(throws: Performer.Error.uncountable) { try Performer.Violinist([Self.note(0, 45, held: .infinity)], on: .init()) }
        #expect(throws: Performer.Error.uncountable) { try Performer.Cellist([Self.note(0, 45, held: .nan)], on: .init()) }
    }

    @Test func `An instrument without strings plays nothing`() throws {
        let lute = Instrument.Lute(strings: .init([], tension: Force.newtons(29)))
        let notes = [Self.note(0), .init(at: 1, pitch: nil, strength: 0.5, held: 0.1)]
        #expect(Performer.Lutenist.course(of: notes[0], among: []) == nil)
        #expect(Performer.Lutenist.course(of: notes[1], among: []) == nil)
        #expect(try Performer.Lutenist(notes, on: lute).hands.plucks.isEmpty)
        #expect(Performer.Fiddler<Stringless>.strung(notes).isEmpty)
        #expect(try Performer.Fiddler(notes, on: Stringless()).strokes.isEmpty)
    }

    @Test func `Hands play the strings for which stops, plucks and a tip are all given`() throws {
        let whole = try Performer.Bassist([Self.note(1, 24), Self.note(1, 31), Self.note(1, 17)], on: Self.bass).hands
        func touched(_ hands: Performer.Hands, strings: Int = 4) throws -> [Bool] {
            var sounding = try Self.sounding()
            sounding.strings.removeLast(4 - strings)
            hands.play(&sounding, at: 0.99)
            return sounding.strings.map { !$0.fingers.isEmpty }
        }
        #expect(try touched(whole) == [true, true, false, true])
        #expect(try touched(whole, strings: 1) == [true])
        #expect(try touched(.init(stops: Array(whole.stops.prefix(1)), plucks: whole.plucks, tips: whole.tips)) == [true, false, false, false])
        #expect(try touched(.init(stops: whole.stops, plucks: Array(whole.plucks.prefix(1)), tips: whole.tips)) == [true, false, false, false])
        #expect(try touched(.init(stops: whole.stops, plucks: whole.plucks, tips: Array(whole.tips.prefix(1)))) == [true, false, false, false])
    }

    @Test func `A fiddler plays the strings the sounding instrument has`() throws {
        let violin = Instrument.Violin()
        let player = try Performer.Violinist([Self.note(0, 43, held: 1), Self.note(0, 50, held: 1)], on: violin)
        var generator = Random.Splitmix64(seed: 7)
        var sounding = violin.sounding(heard: 1, every: Self.step, using: &generator)
        sounding.strings.removeLast(3)
        player.play(&sounding, at: 0.5)
        #expect(sounding.strings.map { $0.bow != nil } == [true])
    }

    @Test func `A stroke before the sound begins is heard ringing from its start`() throws {
        func heard(_ start: Double, lasting: Double) throws -> [Double] {
            var generator = Random.Splitmix64(seed: 3)
            let player = Performer.Timpanist([Self.note(start, 26)])
            return try player.heard(lasting: Time.Duration.seconds(lasting), every: Self.step, keeping: 2, below: 1_500, using: &generator)[0]
        }
        let early = try heard(-480.0 / 48_000, lasting: 0.02)
        let whole = try heard(0, lasting: 0.03)
        #expect(early == Array(whole.dropFirst(240)))
        #expect(early.contains { $0 != 0 })
    }

    @Test func `A drum with no tone below the limit is silent, and a stroke without a step is refused`() throws {
        var generator = Random.Splitmix64(seed: 3)
        let silent = try Performer.Timpanist([Self.note(0, 26)]).heard(lasting: 0.001, every: Self.step, below: 0, using: &generator)
        #expect(silent == [[Double](repeating: 0, count: 48), [Double](repeating: 0, count: 48)])
        #expect(throws: Performer.Error.uncountable) {
            try Performer.Timpanist([Self.note(.infinity, 26)]).heard(lasting: 0.001, every: Self.step, below: 0, using: &generator)
        }
    }

    @Test func `A step too fine for a trumpet's tube is refused`() {
        var generator = Random.Splitmix64(seed: 3)
        let trumpeter = Performer.Trumpeter([Self.note(0, 43)], on: .init())
        #expect(throws: Performer.Error.instrument(.tube)) {
            try trumpeter.heard(lasting: 1e-11, every: 1e-14, using: &generator)
        }
    }

    @Test func `A breath that ends before the sound begins is not heard, and one without an end is refused`() throws {
        var generator = Random.Splitmix64(seed: 3)
        let gone = Performer.Trumpeter([Self.note(-5, 43)], on: .init())
        #expect(try gone.heard(lasting: 0.001, every: Self.step, using: &generator) == [Double](repeating: 0, count: 48))
        let endless = Performer.Trumpeter([Self.note(0, 43, held: .infinity)], on: .init())
        #expect(throws: Performer.Error.uncountable) { try endless.heard(lasting: 0.001, every: Self.step, using: &generator) }
    }
}

extension `Performer Tests`.Limits {
    struct Stringless: Instrument.Bowed {
        static var open: [Pitch] { [] }
        var violin = Instrument.Violin()
        var length: Space::Space.Length<Space.Physical, Double> { violin.length }
        var rosin: Acoustics.String.Rosin { violin.rosin }
        func string(_ course: Cardinal, every interval: Time.Duration.Value<Double>, tuned tuning: Pitch.Tuning) -> Acoustics.String {
            violin.string(course, every: interval, tuned: tuning)
        }
        func impedance(of course: Cardinal, tuned tuning: Pitch.Tuning) -> Double { violin.impedance(of: course, tuned: tuning) }
        func pressure(of course: Cardinal) -> Double { violin.pressure(of: course) }
        func place(raising semitones: Double, on string: Cardinal) -> Space::Space.Length<Space.Physical, Double> { violin.place(raising: semitones, on: string) }
        func fingertip(
            at place: Space::Space.Length<Space.Physical, Double>,
            centre: Acoustics.String.Offset<Space::Space.Measure<1, Space.Physical>>
        ) -> Acoustics.String.Finger { violin.fingertip(at: place, centre: centre) }
        func flat(
            at place: Space::Space.Length<Space.Physical, Double>,
            centre: Acoustics.String.Offset<Space::Space.Measure<1, Space.Physical>>
        ) -> Acoustics.String.Finger { violin.flat(at: place, centre: centre) }
        func pressed(at place: Space::Space.Length<Space.Physical, Double>) -> Space::Space.Length<Space.Physical, Double> { violin.pressed(at: place) }
        func laid(at place: Space::Space.Length<Space.Physical, Double>, on string: Cardinal) -> Space::Space.Length<Space.Physical, Double> {
            violin.laid(at: place, on: string)
        }
        func clearance(at place: Space::Space.Length<Space.Physical, Double>) -> Space::Space.Length<Space.Physical, Double> { violin.clearance(at: place) }
        func body(heard ears: Cardinal, in air: Acoustics.Air, using generator: inout some RandomNumberGenerator) -> [Acoustics.Resonator.Mode] {
            violin.body(heard: ears, in: air, using: &generator)
        }
        func sounding(
            heard ears: Cardinal,
            every interval: Time.Duration.Value<Double>,
            tuned tuning: Pitch.Tuning,
            in air: Acoustics.Air,
            using generator: inout some RandomNumberGenerator
        ) -> Acoustics.String.Bridge { violin.sounding(heard: ears, every: interval, tuned: tuning, in: air, using: &generator) }
    }
}

extension `Performer Tests`.Limits {
    @Test func `A note bowed again at the same pitch keeps the finger down, and shaking, to the end of the last`() throws {
        func note(_ start: Double) -> Performer.Note { Self.note(start, 59, held: 0.4) }
        let violin = Instrument.Violin()
        let player = try Performer.Violinist([note(0.1), note(0.5), note(0.9)], on: violin)
        #expect(player.strokes[2].count == 3)
        #expect(player.stops[2].count == 1)
        let alone = try Performer.Violinist([note(0.9)], on: violin).stops[2][0]
        #expect(player.stops[2].first?.release == alone.release)
        #expect(player.stops[2].first?.leave == alone.leave)
        #expect(player.stops[2].first?.lift == alone.lift)
        var generator = Random.Splitmix64(seed: 7)
        var sounding = violin.sounding(heard: 1, every: Self.step, using: &generator)
        var places = Set<Double>()
        for time in stride(from: 0.8, to: 1.1, by: 0.01) {
            player.play(&sounding, at: Time.Duration.seconds(time))
            places.formUnion(sounding.strings[2].fingers.map(\.place.underlying))
        }
        #expect(places.count > 20)
    }
}

extension `Performer Tests`.Limits {
    @Test func `A stroke with no unrest touches the string where it was placed, one with unrest beside it`() {
        var stroke = Performer.Stroke(start: 1, end: 2, place: 0.3, speed: Velocity.amount(0.2), force: Force.newtons(0.5))
        #expect(stroke.touching(at: 1.5, bridge: 0.33) == 0.3)
        stroke.wander = .init(seed: 3)
        let away = stroke.touching(at: 1.5, bridge: 0.33).underlying - 0.3
        #expect(away != 0 && abs(away) <= 0.03 * Performer.Stroke.unrest.place)
    }

    @Test func `A stroke that swells but ends as it starts has no crest`() {
        let stroke = Performer.Stroke(
            start: 2,
            end: 1.99,
            place: 0.3,
            speed: Velocity.amount(0.2),
            force: Force.newtons(0.5),
            swell: .init(speed: Velocity.amount(0.4), force: Force.newtons(1))
        )
        #expect(stroke.bow(at: 2)?.speed == .zero)
    }

    @Test func `Hearing that stops early is as long as what was heard, with silence for what the filter had still to give`() throws {
        let bass = try Performer.Bassist([Self.note(0.01, 38, held: 0.02)], on: Self.bass)
        let sounding = try Self.sounding()
        let whole = try bass.heard(on: sounding, lasting: 0.2, keeping: 4)
        let heard = try bass.heard(on: sounding, lasting: 0.2, keeping: 4, settling: 0.05, under: 10)
        #expect(heard[0].count == 900)
        #expect(heard[0].prefix(836) == whole[0].prefix(836))
        #expect(heard[0].suffix(64).allSatisfy { $0 == 0 })
    }
}
