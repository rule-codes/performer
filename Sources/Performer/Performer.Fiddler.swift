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
            var stops = [[Stop]](repeating: [], count: open.count)
            var strokes = [[Stroke]](repeating: [], count: open.count)
            var held = [[(start: Double, end: Double, place: Double, cents: Double)]](repeating: [], count: open.count)
            var ends = [Double](repeating: -.infinity, count: open.count)
            var assigned: [(note: Note, string: Int)] = []
            for note in notes.sorted(by: { $0.start < $1.start }) {
                guard let pitch = note.pitch else { continue }
                let reaching = open.indices.filter { open[$0] <= pitch }.reversed()
                let start = note.start.underlying
                let string =
                    reaching.first { ends[$0] <= start + Self.overlap.underlying } ?? reaching.first ?? 0
                ends[string] = start + note.held.underlying
                assigned.append((note, string))
            }
            var direction = 1.0
            var onset = -Double.infinity
            var previous = [Note?](repeating: nil, count: open.count)
            for (index, one) in assigned.enumerated() {
                let note = one.note
                let string = one.string
                let start = note.start.underlying
                let following = assigned.dropFirst(index + 1).first { $0.string == string }?.note
                let next = following?.start.underlying
                // WHY: a slur joins two notes on one string that meet; across strings or a gap it is a new stroke.
                let joined = note.slurred && Self.meets(previous[string], start)
                let joining = following.map { $0.slurred && Self.meets(note, $0.start.underlying) } ?? false
                if joined, let last = strokes[string].last {
                    direction = last.speed.underlying < 0 ? -1 : 1
                } else if start - onset > Self.together.underlying {
                    direction = -direction
                    onset = start
                }
                previous[string] = note
                let raised = note.pitch.map { Double($0.semitones(from: open[string])) } ?? 0
                let stopped = raised > 0.5
                let place = stopped ? instrument.place(raising: raised, on: Cardinal(UInt(string))).underlying : 0
                let ending =
                    joining
                    ? next ?? start + note.held.underlying
                    : Swift.min(
                        start + note.held.underlying,
                        next.map { $0 - Stroke.landing.underlying / 2 } ?? .infinity
                    )
                let strength = Swift.min(Swift.max(note.strength, 0), 1)
                let speed = Self.speed.slow + (Self.speed.fast - Self.speed.slow) * strength
                let beta = Self.beta.far + (Self.beta.near - Self.beta.far) * strength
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
                    let fast = Self.speed.slow + (Self.speed.fast - Self.speed.slow) * crest
                    swell = Stroke.Swell(
                        speed: Velocity.amount(direction * fast),
                        force: Force.newtons(pressure * 2 * impedance * fast / (grip * beta))
                    )
                }
                let from =
                    joined ? strokes[string].last.flatMap { $0.bow(at: $0.end - Time.Duration.seconds(1e-9)) } : nil
                strokes[string].append(
                    Stroke(
                        start: Time.Duration.seconds(start),
                        end: Time.Duration.seconds(ending),
                        place: Space.Physical.metres(length - beta * (length - place)),
                        speed: Velocity.amount(direction * speed),
                        force: Force.newtons(pressure * most),
                        rosin: rosin,
                        swell: swell,
                        from: from,
                        into: joining
                    )
                )
                guard stopped else { continue }
                let at = Space.Physical.metres(place)
                let leave = next ?? ending + Self.ringing.underlying
                stops[string].append(
                    Stop(
                        .pressed,
                        arrive: Time.Duration.seconds(start - 0.09),
                        release: Time.Duration.seconds(Swift.min(ending + Self.ringing.underlying, leave - 0.03)),
                        leave: Time.Duration.seconds(leave),
                        tip: instrument.fingertip(at: at, centre: .zero),
                        flat: instrument.flat(at: at, centre: .zero),
                        pressed: instrument.pressed(at: at),
                        touch: instrument.pressed(at: at) + Space.Physical.metres(0.002),
                        laid: instrument.laid(at: at, on: Cardinal(UInt(string)))
                    )
                )
                held[string].append((start, ending, place, note.vibrato ?? Self.vibrato.cents))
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
    /// Where the bow touches, as a share of the sounding length from the bridge, for the softest and the loudest note
    /// (chosen).
    public static var beta: (far: Double, near: Double) { (0.1, 1.0 / 12) }
    /// How far into a note another note may start on the same string before it goes to another string.
    public static var overlap: Time.Duration.Value<Double> { Time.Duration.seconds(0.03) }
    /// Notes starting within this of each other are one onset, bowed the same way.
    public static var together: Time.Duration.Value<Double> { Time.Duration.seconds(0.02) }
    /// How long a stopping finger stays down after its note's bow has left, so the note rings on.
    public static var ringing: Time.Duration.Value<Double> { Time.Duration.seconds(0.25) }
    /// The vibrato: how fast, how wide either way in cents, and when it starts after the note and how long it takes
    /// to widen (chosen, near what violinists measure: about 5.5 Hz and a fifth of a semitone).
    public static var vibrato: (rate: Double, cents: Double, delay: Double, widen: Double) { (5.5, 20, 0.15, 0.25) }

    /// Whether `note` lasts until `start`, within an onset's slack, so a note starting then can be slurred onto it.
    static func meets(_ note: Performer.Note?, _ start: Double) -> Bool {
        guard let note else { return false }
        let end = (note.start + note.held).underlying
        return note.start.underlying < start && end >= start - together.underlying
    }

    /// Where a stopping finger is moved by vibrato at `time`, for a note from `start` to `end` stopped at `place`.
    func trembling(_ place: Double, from start: Double, to end: Double, cents: Double, at time: Double) -> Double {
        guard cents != 0 else { return place }
        let vibrato = Self.vibrato
        let length = instrument.length.underlying
        let reach = (length - place) * (1 - Double.math.pow(2, -cents / 1_200))
        let width =
            Easing<Double>.smootherstep(
                from: start + vibrato.delay,
                to: start + vibrato.delay + vibrato.widen,
                at: time
            )
            * (1 - Easing<Double>.smootherstep(from: end - 0.1, to: end, at: time))
        return place + reach * width * Double.math.sin(2 * Double.pi * vibrato.rate * (time - start - vibrato.delay))
    }

    /// Sets the player's fingers and bow on the strings as they are at `time`. Call it before each step.
    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        let now = time.underlying
        for string in sounding.strings.indices.prefix(strokes.count) {
            var bow: Acoustics.String.Bow?
            for stroke in strokes[string] where stroke.near(at: time) {
                if let drawn = stroke.bow(at: time) { bow = drawn }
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
                    finger.place = Space.Physical.metres(
                        trembling(note.place, from: note.start, to: note.end, cents: note.cents, at: now)
                    )
                }
                fingers.append(finger)
            }
            sounding.strings[string].fingers = fingers
        }
    }
}
