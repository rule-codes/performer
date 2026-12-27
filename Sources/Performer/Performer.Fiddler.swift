internal import Easing
internal import Numeric

extension Performer {
    public struct Fiddler<Fiddle: Instrument.Bowed>: Sendable {
        public let instrument: Fiddle
        public let stops: [[Stop]]
        public let strokes: [[Stroke]]
        public let idle: [Acoustics.String.Finger]
        let notes: [[(start: Double, end: Double, place: Double, cents: Double)]]

        public init(
            _ score: some Performer.Score,
            on instrument: Fiddle,
            tuned tuning: Pitch.Tuning = .standard,
            rules: Rules = .init()
        ) throws(Performer.Error) {
            try self.init(rules.perform(score), on: instrument, tuned: tuning)
        }

        public init(_ notes: [Note], on instrument: Fiddle, tuned tuning: Pitch.Tuning = .standard) throws(Performer.Error) {
            self.instrument = instrument
            let open = Fiddle.open
            let length = instrument.length.underlying
            var lines = open.map { (open: $0, stops: [Stop](), strokes: [Stroke](), held: [(start: Double, end: Double, place: Double, cents: Double)](), previous: Note?.none) }
            let assigned = Self.strung(notes)
            func joins(_ one: Note, _ next: Note) -> Bool {
                let gap = next.start.underlying - (one.start + one.held).underlying
                return one.start < next.start && gap <= (next.slurred ? Self.slur : Self.legato).underlying
            }
            func rolls(_ one: Note, _ next: Note) -> Bool {
                joins(one, next) && (one.start + one.held).underlying <= next.start.underlying + Self.overlap.underlying
            }
            var direction = 1.0
            var onset = -Double.infinity
            var travelled = 0.0
            var behind = 0.0
            for (index, (note, pitch, string)) in assigned.enumerated() where 0 <= string && string < lines.count {
                let course = Cardinal(UInt(bitPattern: string))
                let start = note.start.underlying
                let following = assigned.dropFirst(index + 1).first { $0.string == string }?.note
                let after = index + 1 < assigned.count ? assigned[index + 1] : nil
                let before = index > 0 ? assigned[index - 1] : nil
                let next = following?.start.underlying
                let joined = lines[string].previous.map { joins($0, note) } ?? false
                let joining = following.map { joins(note, $0) } ?? false
                let crossed = !joined && (before.map { $0.string != string && rolls($0.note, note) } ?? false)
                let crossing = !joining && (after.map { $0.string != string && rolls(note, $0.note) } ?? false)
                let strength = Swift.min(Swift.max(note.strength, 0), 1)
                let speed = Self.drawn(strength)
                let reach = speed * note.held.underlying
                let room = (joined || crossed) && note.slurred && travelled + reach <= Self.bow.underlying
                if joined, room, let last = lines[string].strokes.last {
                    direction = last.speed.underlying < 0 ? -1 : 1
                    behind = travelled
                } else if crossed, room {
                    behind = travelled
                } else if !(crossed && room), start - onset > Self.together.underlying {
                    direction = -direction
                    onset = start
                    travelled = 0
                    behind = 0
                }
                let raised = (pitch.semitones - lines[string].open.semitones).approximation
                let stopped = raised > 0.5
                let place = stopped ? instrument.place(raising: raised, on: course).underlying : 0
                let ending: Double
                if joining, let next {
                    ending = next
                } else if crossing, let after {
                    ending = after.note.start.underlying + Stroke.lift.underlying
                } else {
                    ending = Swift.min(
                        start + note.held.underlying,
                        next.map { $0 - Stroke.landing.underlying - Stroke.stopping.resting.underlying - Stroke.lift.underlying } ?? .infinity
                    )
                }
                let beta = Self.beta.far * Double.math.pow(Self.beta.near / Self.beta.far, strength)
                let rosin = instrument.rosin
                let impedance = instrument.impedance(of: course, tuned: tuning)
                let pressure = instrument.pressure(of: course)
                let grip = (rosin.still - rosin.sliding).underlying
                let most = 2 * impedance * speed / (grip * beta)
                var swell: Stroke.Swell?
                if note.swell != 0 {
                    let crest = Swift.min(Swift.max(strength + note.swell, 0), 1)
                    let fast = Self.drawn(crest)
                    swell = Stroke.Swell(
                        speed: Velocity.amount(direction * fast),
                        force: Force.newtons(pressure * 2 * impedance * fast / (grip * beta))
                    )
                }
                let at = Space.Physical.metres(length - beta * (length - place))
                let from: Acoustics.String.Bow? =
                    joined
                    ? lines[string].strokes.last.flatMap { $0.bow(at: $0.end - Time.Duration.seconds(1e-9)) }
                    : crossed
                        ? Acoustics.String.Bow(place: at, speed: Velocity.amount(direction * speed), force: .zero, rosin: rosin)
                        : nil
                let period = 1 / pitch.frequency(in: tuning).underlying
                let rise = Swift.min(Swift.max(Self.speaking.periods * period, Self.speaking.least), Self.speaking.most)
                let bows = Swift.max(try Performer.counted(((behind + speed * (ending - start)) / Self.bow.underlying).rounded(.up)), 1)
                let wander = (joined ? lines[string].strokes.last?.wander : nil) ?? Performer.Wander(for: note, string: string)
                let each = (ending - start) / Double(bows)
                var taken = from
                let whole = (start: Time.Duration.seconds(start), end: Time.Duration.seconds(ending))
                var begins = start
                for turn in 1...bows {
                    let last = turn == bows
                    let ends = last ? ending : begins + each
                    let stroke = Stroke(
                        start: Time.Duration.seconds(begins),
                        end: Time.Duration.seconds(ends),
                        place: at,
                        speed: Velocity.amount(direction * speed),
                        force: Force.newtons(pressure * most),
                        rosin: rosin,
                        swell: swell.map { .init(speed: Velocity.amount(direction * $0.speed.underlying.magnitude), force: $0.force) },
                        from: taken,
                        into: last ? joining : true,
                        rise: Time.Duration.seconds(rise),
                        ending: crossing ? .lifted : .stopped,
                        wander: wander,
                        swelling: bows > 1 && whole.start <= whole.end ? whole.start...whole.end : nil
                    )
                    lines[string].strokes.append(stroke)
                    guard !last else { break }
                    taken = stroke.bow(at: stroke.end - Time.Duration.seconds(1e-9))
                    direction = -direction
                    begins = ends
                }
                travelled = bows > 1 ? speed * each : Swift.max(travelled, behind + speed * (ending - start))
                let earlier = lines[string].previous
                lines[string].previous = note
                let lift = joining ? 0 : Stop.periods * period
                let lying = (Stop.pace.relax + Self.ringing).underlying
                let leave = joining ? ending : Swift.min(ending + lying, next.map { $0 - lift - 0.09 } ?? .infinity)
                let release = joining ? ending : Swift.max(Swift.min(ending, leave - Stop.pace.relax.underlying), start)
                guard stopped else {
                    guard !joining, !crossing else { continue }
                    let spot = Space.Physical.metres(Self.lying * length)
                    let tip = instrument.fingertip(at: spot, centre: .zero)
                    lines[string].stops.append(
                        Stop(
                            .ending,
                            arrive: Time.Duration.seconds(release),
                            release: Time.Duration.seconds(release),
                            leave: Time.Duration.seconds(leave),
                            lift: Time.Duration.seconds(lift),
                            tip: tip,
                            flat: instrument.flat(at: spot, centre: .zero),
                            pressed: instrument.pressed(at: spot),
                            touch: tip.radius - Self.weight,
                            laid: instrument.laid(at: spot, on: course)
                        )
                    )
                    lines[string].held.append((start, ending, 0, 0))
                    continue
                }
                if joined, earlier?.pitch == note.pitch, var stop = lines[string].stops.popLast(), var sounded = lines[string].held.popLast() {
                    stop.release = Time.Duration.seconds(release)
                    stop.leave = Time.Duration.seconds(leave)
                    stop.lift = Time.Duration.seconds(lift)
                    sounded.end = ending
                    lines[string].stops.append(stop)
                    lines[string].held.append(sounded)
                    continue
                }
                let above = joined && place > (lines[string].held.last?.place ?? -1) && earlier?.pitch != nil
                let down = above ? Self.landing : Stop.pace.down
                let arrive = above ? start - Stop.landing.laid * down.underlying : start - 0.09
                let spot = Space.Physical.metres(place)
                lines[string].stops.append(
                    Stop(
                        .pressed,
                        arrive: Time.Duration.seconds(arrive),
                        down: down,
                        release: Time.Duration.seconds(release),
                        leave: Time.Duration.seconds(leave),
                        lift: Time.Duration.seconds(lift),
                        tip: instrument.fingertip(at: spot, centre: .zero),
                        flat: instrument.flat(at: spot, centre: .zero),
                        pressed: instrument.pressed(at: spot),
                        touch: instrument.pressed(at: spot) + Space.Physical.metres(0.002),
                        laid: instrument.laid(at: spot, on: course)
                    )
                )
                lines[string].held.append((start, ending, place, note.vibrato ?? Self.vibrato.cents * (0.6 + 0.8 * strength)))
            }
            self.stops = lines.map(\.stops)
            self.strokes = lines.map(\.strokes)
            self.notes = lines.map(\.held)
            self.idle = lines.map { _ in
                instrument.fingertip(
                    at: Space.Physical.metres(0.1 * length),
                    centre: .init(up: Space.Physical.metres(0.05))
                )
            }
        }
    }

    public typealias Violinist = Fiddler<Instrument.Violin>
    public typealias Cellist = Fiddler<Instrument.Cello>
}

extension Performer.Fiddler: Performer.Playing {}

extension Performer.Fiddler {
    package static func strung(_ notes: [Performer.Note]) -> [(note: Performer.Note, pitch: Pitch, string: Int)] {
        let open = Fiddle.open
        var courses = open.enumerated().reversed().map { (string: $0.offset, open: $0.element, ends: -Double.infinity) }
        var assigned: [(note: Performer.Note, pitch: Pitch, string: Int)] = []
        assigned.reserveCapacity(notes.count)
        for note in notes.sorted(by: { $0.start < $1.start }) {
            guard let pitch = note.pitch else { continue }
            let start = note.start.underlying
            func reaches(_ course: (string: Int, open: Pitch, ends: Double)) -> Bool { course.open <= pitch }
            func free(_ course: (string: Int, open: Pitch, ends: Double)) -> Bool { reaches(course) && course.ends <= start + overlap.underlying }
            let shaken = (note.vibrato ?? vibrato.cents) != 0 && note.held >= long
            let stopped = courses.firstIndex { free($0) && (!shaken || pitch > $0.open) }
            guard let chosen = stopped ?? courses.firstIndex(where: free) ?? courses.firstIndex(where: reaches) ?? courses.indices.last else { continue }
            courses[chosen].ends = start + note.held.underlying
            assigned.append((note, pitch, courses[chosen].string))
        }
        return assigned
    }

    package var touched: [[(start: Double, end: Double)]] {
        zip(strokes, stops).map { strokes, stops in
            let bowed = strokes.map { stroke in
                ((stroke.start - (stroke.from == nil ? Performer.Stroke.landing : .zero)).underlying, stroke.gone.underlying)
            }
            let stopped = stops.map { stop in
                ((stop.kind == .ending ? stop.release : stop.arrive).underlying, (stop.leave + stop.lift + Performer.Stop.pace.away).underlying)
            }
            return (bowed + stopped).sorted { $0.0 < $1.0 }.map { (start: $0.0, end: $0.1) }
        }
    }

    public static var speed: (slow: Double, fast: Double) { (0.2, 0.5) }
    public static func drawn(_ strength: Double) -> Double { speed.slow * Double.math.pow(speed.fast / speed.slow, strength) }
    public static var beta: (far: Double, near: Double) { (0.1, 1.0 / 12) }
    public static var landing: Time.Duration.Value<Double> { Time.Duration.seconds(0.012) }
    public static var bow: Space::Space.Length<Space.Physical, Double> { Space.Physical.metres(0.55) }
    public static var overlap: Time.Duration.Value<Double> { Time.Duration.seconds(0.03) }
    public static var together: Time.Duration.Value<Double> { Time.Duration.seconds(0.02) }
    public static var ringing: Time.Duration.Value<Double> { Time.Duration.seconds(0.25) }
    public static var lying: Double { 0.3 }
    public static var weight: Space::Space.Length<Space.Physical, Double> { Space.Physical.metres(0.0015) }
    public static var legato: Time.Duration.Value<Double> { Time.Duration.seconds(0.2) }
    public static var slur: Time.Duration.Value<Double> { Time.Duration.seconds(1) }
    public static var long: Time.Duration.Value<Double> { Time.Duration.seconds(0.4) }
    public static var speaking: (periods: Double, least: Double, most: Double) {
        (8, 0.03, 0.25)
    }
    public static var vibrato: (rate: Double, cents: Double, delay: Double, widen: Double) { (5.5, 20, 0.15, 0.25) }

    public static var shaking: (rate: Double, width: Double, changing: Double) {
        (0.07, 0.6, 3)
    }

    func trembling(_ place: Double, from start: Double, to end: Double, cents: Double, at time: Double, string: Int) -> Double {
        let vibrato = Self.vibrato
        let shaking = Self.shaking
        let wander = Performer.Wander(at: Time.Duration.seconds(start), string: string, more: [place.bitPattern, end.bitPattern])
        let delay = vibrato.delay * (1 + 0.5 * wander.draw(0, channel: 7))
        let length = instrument.length.underlying
        let reach = (length - place) * (1 - Double.math.pow(2, -cents / 1_200))
        let width =
            Easing<Double>.smootherstep(
                from: start + delay,
                to: start + delay + vibrato.widen,
                at: time
            )
            * (1 - Easing<Double>.smootherstep(from: end - 0.1, to: end, at: time))
            * (1 + shaking.width * wander.value(at: time, rate: shaking.changing, channel: 5))
        let astray = shaking.rate * vibrato.rate / shaking.changing * wander.value(at: time, rate: shaking.changing, channel: 6)
        return place + reach * width * Double.math.sin(2 * Double.pi * (vibrato.rate * (time - start - delay) + astray))
    }

    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        let now = time.underlying
        for string in strokes.indices where string < sounding.strings.count && string < stops.count && string < idle.count && string < notes.count {
            let held = notes[string]
            var bow: Acoustics.String.Bow?
            for stroke in strokes[string] {
                guard var drawn = stroke.bow(at: time) else { continue }
                let moved = stroke.touching(at: now, bridge: instrument.length.underlying) - stroke.place
                drawn.place += moved
                bow = drawn
            }
            sounding.strings[string].bow = bow
            guard stops[string].contains(where: { $0.near(at: time) }) else {
                if !sounding.strings[string].fingers.isEmpty { sounding.strings[string].fingers = [] }
                continue
            }
            var fingers: [Acoustics.String.Finger] = []
            fingers.reserveCapacity(2)
            for slot in [0, 1] {
                var finger = idle[string]
                for (index, stop) in stops[string].enumerated() where index % 2 == slot && index < held.count && stop.near(at: time) {
                    finger = stop.finger(at: time)
                    let note = held[index]
                    guard note.cents != 0 else { continue }
                    finger.place = Space.Physical.metres(
                        trembling(note.place, from: note.start, to: note.end, cents: note.cents, at: now, string: string)
                    )
                }
                fingers.append(finger)
            }
            sounding.strings[string].fingers = fingers
        }
    }
}
