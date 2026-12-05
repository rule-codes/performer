internal import Dependency
internal import Easing
internal import Numeric

extension Performer {
    /// A player of a bowed instrument: each note becomes a stroke of the bow on one string and, unless the string is
    /// open, a fingertip that stops it, with vibrato on a held note.
    ///
    /// Each note goes to the highest string that reaches it and isn't still sounding another note, so a chord spreads
    /// over the strings and is bowed on all of them at once, as a section plays it. Notes that start together are
    /// bowed the same way; each new onset turns the bow.
    ///
    /// How hard a note is played sets the bow as a player does (Schelleng 1973): faster and nearer the bridge for a
    /// louder note, from 0.2 m/s at a tenth of the string to 0.5 m/s at a twelfth. It is pressed with the string's own
    /// share of the most force that still gives Helmholtz motion there, 2 Z₀ v / ((μ_s − μ_d) β): the middle of the
    /// range in which that string settles (`Instrument.Bowed.pressure(of:)`). Since the force follows the speed and
    /// the place, every strength keeps the bow at that share.
    public struct Fiddler<Fiddle: Instrument.Bowed>: Sendable {
        public let instrument: Fiddle
        /// Per string, the stopping fingers, in the order they come.
        public let stops: [[Stop]]
        /// Per string, the bow's strokes, in the order they come.
        public let strokes: [[Stroke]]
        /// Per string, a stopping finger held away from it.
        public let idle: [Acoustics.String.Finger]
        /// Per string, each stop's vibrato: when its note starts and ends.
        let notes: [[(start: Double, end: Double, place: Double, cents: Double)]]

        /// The player playing `score` as the rules perform it.
        public init(_ score: some Performer.Score, on instrument: Fiddle, rules: Rules = .init()) {
            self.init(rules.perform(score), on: instrument)
        }

        /// The player playing `notes` as they are.
        public init(_ notes: [Note], on instrument: Fiddle) {
            self.instrument = instrument
            let open = Fiddle.open
            let length = instrument.length.underlying
            let tuning = Dependency.Scope.current[Instrument.Tuning.self]
            var stops = [[Stop]](repeating: [], count: open.count)
            var strokes = [[Stroke]](repeating: [], count: open.count)
            var held = [[(start: Double, end: Double, place: Double, cents: Double)]](repeating: [], count: open.count)
            var ends = [Double](repeating: -.infinity, count: open.count)
            var assigned: [(note: Note, string: Int)] = []
            for note in notes.sorted(by: { $0.start < $1.start }) {
                guard let pitch = note.pitch else { continue }
                let start = note.start.underlying
                let reaching = open.indices.filter { open[$0] <= pitch }.reversed()
                let free = reaching.filter { ends[$0] <= start + Self.overlap.underlying }
                // WHY: an open string has no finger to shake, so a held note that asks for vibrato goes to the string
                // below, stopped, as a player takes it.
                let shaken = (note.vibrato ?? Self.vibrato.cents) != 0 && note.held >= Self.long
                let stopped = free.first { !shaken || pitch.semitones.advanced(by: -(open[$0]).semitones) > 0 }
                let string = stopped ?? free.first ?? reaching.first ?? 0
                ends[string] = start + note.held.underlying
                assigned.append((note, string))
            }
            /// Whether the bow stays on the string from `one` into `next` on the same string: a slur, or two notes
            /// with no more than a breath between them, which a player joins with a change of bow.
            func joins(_ one: Note, _ next: Note) -> Bool {
                let gap = next.start.underlying - (one.start + one.held).underlying
                return one.start < next.start && gap <= (next.slurred ? Self.slur : Self.legato).underlying
            }
            /// Whether the bow rolls from `one` to `next` on another string: they join, and `one` is not held on
            /// under `next`, as a chord's notes are.
            func rolls(_ one: Note, _ next: Note) -> Bool {
                joins(one, next) && (one.start + one.held).underlying <= next.start.underlying + Self.overlap.underlying
            }
            var direction = 1.0
            var onset = -Double.infinity
            var travelled = 0.0
            var behind = 0.0
            var previous = [Note?](repeating: nil, count: open.count)
            for (index, one) in assigned.enumerated() {
                let note = one.note
                let string = one.string
                let start = note.start.underlying
                let following = assigned.dropFirst(index + 1).first { $0.string == string }?.note
                let after = index + 1 < assigned.count ? assigned[index + 1] : nil
                let before = index > 0 ? assigned[index - 1] : nil
                let next = following?.start.underlying
                let joined = previous[string].map { joins($0, note) } ?? false
                let joining = following.map { joins(note, $0) } ?? false
                // WHY: between two joined notes on different strings the bow rolls from one string onto the next,
                // already moving: the same way for a slur, turned for a change of bow.
                let crossed = !joined && (before.map { $0.string != string && rolls($0.note, note) } ?? false)
                let crossing = !joining && (after.map { $0.string != string && rolls(note, $0.note) } ?? false)
                let strength = Swift.min(Swift.max(note.strength, 0), 1)
                let speed = Self.drawn(strength)
                // WHY: a bow has a length. A slur that would run past its end turns the bow instead, as a player
                // divides a long slur over two bows.
                let reach = speed * note.held.underlying
                let room = (joined || crossed) && note.slurred && travelled + reach <= Self.bow.underlying
                if joined, room, let last = strokes[string].last {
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
                let raised = note.pitch.map { Double($0.semitones.advanced(by: -(open[string]).semitones)) } ?? 0
                let stopped = raised > 0.5
                let place = stopped ? instrument.place(raising: raised, on: Cardinal(UInt(string))).underlying : 0
                let ending =
                    joining
                    ? next ?? start + note.held.underlying
                    : crossing
                        ? (after?.note.start.underlying ?? start) + Stroke.lift.underlying
                        : Swift.min(
                            start + note.held.underlying,
                            next.map { $0 - Stroke.landing.underlying - Stroke.stopping.resting.underlying - Stroke.lift.underlying } ?? .infinity
                        )
                let beta = Self.beta.far * Double.math.pow(Self.beta.near / Self.beta.far, strength)
                let rosin = instrument.rosin
                let impedance = instrument.impedance(of: Cardinal(UInt(string)))
                let pressure = instrument.pressure(of: Cardinal(UInt(string)))
                let grip = (rosin.still - rosin.sliding).underlying
                let most = 2 * impedance * speed / (grip * beta)
                var swell: Stroke.Swell?
                if note.swell != 0 {
                    // WHY: the swell moves the bow's speed as a stronger note's would, and its force with it, at the
                    // note's own place, so the bow stays at the same share of Schelleng's most force.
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
                    ? strokes[string].last.flatMap { $0.bow(at: $0.end - Time.Duration.seconds(1e-9)) }
                    : crossed
                        ? Acoustics.String.Bow(place: at, speed: Velocity.amount(direction * speed), force: .zero, rosin: rosin)
                        : nil
                let period = 1 / (note.pitch?.frequency(in: tuning).underlying ?? 440)
                let rise = Swift.min(Swift.max(Self.speaking.periods * period, Self.speaking.least), Self.speaking.most)
                // WHY: a note longer than the bow is drawn in several bows of equal length, each turning on the string.
                let bows = Swift.max(Int(((behind + speed * (ending - start)) / Self.bow.underlying).rounded(.up)), 1)
                let wander = (joined ? strokes[string].last?.wander : nil) ?? Performer.Wander(for: note, string: string)
                let each = (ending - start) / Double(bows)
                var taken = from
                let turns = Array(sequence(first: start) { $0 + each }.prefix(bows))
                for (begins, ends) in zip(turns, turns.dropFirst() + [ending]) {
                    let last = ends == ending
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
                        swelling: bows > 1 ? Time.Duration.seconds(start)...Time.Duration.seconds(ending) : nil
                    )
                    strokes[string].append(stroke)
                    guard !last else { break }
                    taken = stroke.bow(at: stroke.end - Time.Duration.seconds(1e-9))
                    direction = -direction
                }
                // WHY: notes that start together are drawn by the same stretch of the bow, so they add nothing.
                travelled = bows > 1 ? speed * each : Swift.max(travelled, behind + speed * (ending - start))
                let earlier = previous[string]
                previous[string] = note
                // WHY: a note ends when the player ends it. As the bow comes to rest the stopping finger relaxes and
                // lies on the string, or a finger is laid on an open one, and takes its weight off only once the
                // string is still; lifted from a string that moves, it would hand the note to the open string.
                let lift = joining ? 0 : Stop.periods * period
                let lying = (Stop.pace.relax + Self.ringing).underlying
                let leave = joining ? ending : Swift.min(ending + lying, next.map { $0 - lift - 0.09 } ?? .infinity)
                let release = joining ? ending : Swift.max(Swift.min(ending, leave - Stop.pace.relax.underlying), start)
                guard stopped else {
                    guard !joining, !crossing else { continue }
                    let spot = Space.Physical.metres(Self.lying * length)
                    let tip = instrument.fingertip(at: spot, centre: .zero)
                    stops[string].append(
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
                            laid: instrument.laid(at: spot, on: Cardinal(UInt(string)))
                        )
                    )
                    held[string].append((start, ending, 0, 0))
                    continue
                }
                if joined, earlier?.pitch == note.pitch, !stops[string].isEmpty {
                    // WHY: a pitch played again keeps its finger down.
                    stops[string][stops[string].endIndex - 1].release = Time.Duration.seconds(release)
                    stops[string][stops[string].endIndex - 1].leave = Time.Duration.seconds(leave)
                    stops[string][stops[string].endIndex - 1].lift = Time.Duration.seconds(lift)
                    held[string][held[string].endIndex - 1].end = ending
                    continue
                }
                // WHY: onto a string that sounds, a finger above the one that holds it comes down as the note
                // starts: any sooner and the new pitch sounds before its time. One below it changes nothing until
                // the upper one lifts, so it is set early.
                let above = joined && place > (held[string].last?.place ?? -1) && (earlier.map { $0.pitch != nil } ?? false)
                let down = above ? Self.landing : Stop.pace.down
                let arrive = above ? start - Stop.landing.laid * down.underlying : start - 0.09
                let spot = Space.Physical.metres(place)
                stops[string].append(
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
                        laid: instrument.laid(at: spot, on: Cardinal(UInt(string)))
                    )
                )
                held[string].append((start, ending, place, note.vibrato ?? Self.vibrato.cents * (0.6 + 0.8 * strength)))
            }
            self.stops = stops
            self.strokes = strokes
            self.notes = held
            self.idle = open.indices.map { _ in
                instrument.fingertip(
                    at: Space.Physical.metres(0.1 * length),
                    centre: .init(up: Space.Physical.metres(0.05))
                )
            }
        }
    }

    /// A violinist.
    public typealias Violinist = Fiddler<Instrument.Violin>
    /// A cellist.
    public typealias Cellist = Fiddler<Instrument.Cello>
}

extension Performer.Fiddler: Performer.Playing {}

extension Performer.Fiddler {
    /// The bow's speed for the softest and the loudest note (chosen, within what players use: Schelleng 1973). WHY not
    /// slower: drawn at 0.1 m/s an eighth from the bridge, the strings settle into Helmholtz motion only at scattered
    /// pressures, and the cello's A at none; from 0.2 m/s a tenth from the bridge every string has a range of
    /// pressure that settles (`Instrument.Bowed.pressure(of:)`). That leaves about 10 dB between the softest and the
    /// loudest note, where Helmholtz motion's amplitude, v / β, would give 20 dB.
    public static var speed: (slow: Double, fast: Double) { (0.2, 0.5) }
    /// How fast the bow is drawn for a note of `strength`, from 0 to 1. WHY: the level a bowed string gives goes
    /// with the bow's speed over its distance from the bridge, and both go from their softest to their loudest by
    /// equal ratios for equal steps of strength, so equal steps of strength are equal steps in decibels.
    public static func drawn(_ strength: Double) -> Double { speed.slow * Double.math.pow(speed.fast / speed.slow, strength) }
    /// Where the bow touches, as a share of the sounding length from the bridge, for the softest and the loudest note
    /// (chosen).
    public static var beta: (far: Double, near: Double) { (0.1, 1.0 / 12) }
    /// How long a finger takes to come down onto a string that sounds under the bow (chosen: a player's finger
    /// lands in about a hundredth of a second; slower, and the string is damped under it before the new note).
    public static var landing: Time.Duration.Value<Double> { Time.Duration.seconds(0.012) }
    /// How much of the bow's hair a player draws before turning it (chosen: a violin bow's hair is 0.65 m long, a
    /// cello bow's 0.60 m).
    public static var bow: Space::Space.Length<Space.Physical, Double> { Space.Physical.metres(0.55) }
    /// How far into a note another note may start on the same string before it goes to another string.
    public static var overlap: Time.Duration.Value<Double> { Time.Duration.seconds(0.03) }
    /// Notes starting within this of each other are one onset, bowed the same way.
    public static var together: Time.Duration.Value<Double> { Time.Duration.seconds(0.02) }
    /// How long a relaxed finger lies on the string after its note, before it leaves (chosen).
    public static var ringing: Time.Duration.Value<Double> { Time.Duration.seconds(0.25) }
    /// Where a finger is laid on an open string to end its note, as a share of the string from the nut, and how far
    /// it presses the resting string down (chosen).
    public static var lying: Double { 0.3 }
    public static var weight: Space::Space.Length<Space.Physical, Double> { Space.Physical.metres(0.0015) }
    /// The longest gap between two notes on one string over which the bow stays on it and changes direction, and
    /// the longest over which a slur still holds (chosen). WHY: a player reads a note written a little short of the
    /// next as played to it; only a real rest lifts the bow.
    public static var legato: Time.Duration.Value<Double> { Time.Duration.seconds(0.2) }
    public static var slur: Time.Duration.Value<Double> { Time.Duration.seconds(1) }
    /// From how long a note is held that its vibrato decides its string (chosen).
    public static var long: Time.Duration.Value<Double> { Time.Duration.seconds(0.4) }
    /// How long the bow takes to reach its speed from rest: so many periods of the note, within bounds (chosen). A low string needs longer to speak than a high one, as its periods are longer.
    public static var speaking: (periods: Double, least: Double, most: Double) {
        (8, 0.03, 0.25)
    }
    /// The vibrato: how fast, how wide either way in cents, and when it starts after the note and how long it takes
    /// to widen (chosen, near what violinists measure: about 5.5 Hz and a fifth of a semitone).
    public static var vibrato: (rate: Double, cents: Double, delay: Double, widen: Double) { (5.5, 20, 0.15, 0.25) }

    /// Whether `note` lasts until `start`, within an onset's slack, so a note starting then can be slurred onto it.
    static func meets(_ note: Performer.Note?, _ start: Double) -> Bool {
        guard let note else { return false }
        let end = (note.start + note.held).underlying
        return note.start.underlying < start && end >= start - together.underlying
    }

    /// How far a vibrato's speed and width stray, as shares either way, and how many times a second they change
    /// (chosen, to fit: in a recorded violin note the rate spreads about half a hertz and the width changes 17 to
    /// 41 % from one shake to the next).
    public static var shaking: (rate: Double, width: Double, changing: Double) {
        (0.07, 0.6, 3)
    }

    /// Where a stopping finger is moved by vibrato at `time`, for a note from `start` to `end` stopped at `place`.
    ///
    /// The shake is a hand's: it starts a little sooner or later on each note, and its speed and width stray as it
    /// goes, by the note's own unrest.
    func trembling(_ place: Double, from start: Double, to end: Double, cents: Double, at time: Double, string: Int) -> Double {
        guard cents != 0 else { return place }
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
        // WHY: the shake's phase is its speed summed over time; a phase that strays slowly is a speed that strays.
        // A stray of `rate` of the speed, changing `changing` times a second, is this much phase.
        let astray = shaking.rate * vibrato.rate / shaking.changing * wander.value(at: time, rate: shaking.changing, channel: 6)
        return place + reach * width * Double.math.sin(2 * Double.pi * (vibrato.rate * (time - start - delay) + astray))
    }

    /// Sets the player's fingers and bow on the strings as they are at `time`. Call it before each step.
    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        let now = time.underlying
        for string in sounding.strings.indices.prefix(strokes.count) {
            var bow: Acoustics.String.Bow?
            for stroke in strokes[string] where stroke.near(at: time) {
                guard var drawn = stroke.bow(at: time) else { continue }
                // WHY: the arm's unrest moves the hair toward and away from the bridge; only the player knows where
                // the bridge is.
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
                for (index, stop) in stops[string].enumerated() where index % 2 == slot && stop.near(at: time) {
                    finger = stop.finger(at: time)
                    let note = notes[string][index]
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
