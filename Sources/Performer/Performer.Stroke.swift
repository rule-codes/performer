internal import Easing
internal import Numeric

extension Performer {
    /// One bow stroke on one string for one note: the bow is set down on the string, drawn, and lifted off while it is
    /// still moving, so the string rings on after it.
    ///
    /// The bow comes down at no speed and presses fully before it moves, then gathers speed. It lifts in the last
    /// moments of the note, still drawn, and slows to a stop once it is off the string. Each part runs along
    /// swift-easing's `smootherstep`, so neither the force nor the speed jumps.
    public struct Stroke: Hashable, Sendable {
        /// When the bow starts to move, from the start of the performance.
        public var start: Time.Duration.Value<Double>
        /// When the note ends and the bow has left the string.
        public var end: Time.Duration.Value<Double>
        /// Where along the string the hair touches it, from the nut.
        public var place: Space::Space.Length<Space.Physical, Double>
        /// How fast the bow is drawn, signed: down-bow and up-bow go opposite ways.
        public var speed: Velocity.Value<Double>
        /// How hard the bow presses while it is drawn.
        public var force: Force.Value<Double>
        /// How rosin grips.
        public var rosin: Acoustics.String.Rosin
        /// Where the bow is at the middle of the note, for a note that swells; nil for an even one.
        public var swell: Swell?
        /// For a slurred note, the bow as the note before left it: the stroke starts there, already on the string and
        /// moving, and eases to its own over `attack`. Nil for a stroke that sets the bow down.
        public var from: Acoustics.String.Bow?
        /// Whether the next note is slurred onto this stroke, so the bow stays on the string at the end.
        public var into: Bool

        public init(
            start: Time.Duration.Value<Double>,
            end: Time.Duration.Value<Double>,
            place: Space::Space.Length<Space.Physical, Double>,
            speed: Velocity.Value<Double>,
            force: Force.Value<Double>,
            rosin: Acoustics.String.Rosin = .init(),
            swell: Swell? = nil,
            from: Acoustics.String.Bow? = nil,
            into: Bool = false
        ) {
            self.start = start
            self.end = end
            self.place = place
            self.speed = speed
            self.force = force
            self.rosin = rosin
            self.swell = swell
            self.from = from
            self.into = into
        }
    }
}

extension Performer.Stroke {
    /// How long before the bow moves it comes down onto the string (chosen).
    public static let landing = Time.Duration.seconds(0.015)
    /// How long the bow takes to reach its speed (chosen).
    public static let attack = Time.Duration.seconds(0.04)
    /// How long before the end the bow starts to lift, and how long it slows after (chosen).
    public static let lift = Time.Duration.seconds(0.03)

    /// Whether the bow is on or near the string at `time`.
    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        time >= start - (from == nil ? Self.landing : .zero) && time < end + (into ? .zero : Self.lift)
    }

    /// The speed and force the bow is drawn with at `time`, before it lands or lifts: its own, or on the way to
    /// `swell` and back.
    func drawing(at time: Double) -> (speed: Velocity.Value<Double>, force: Force.Value<Double>) {
        guard let swell else { return (speed, force) }
        let along = Swift.min(Swift.max((time - start.underlying) / (end - start).underlying, 0), 1)
        let rise = Double.math.sin(Double.pi * along)
        return (speed + (swell.speed - speed) * rise, force + (swell.force - force) * rise)
    }

    /// The bow as it is at `time`, or nil once it has left.
    public func bow(at time: Time.Duration.Value<Double>) -> Acoustics.String.Bow? {
        guard near(at: time) else { return nil }
        let time = time.underlying
        let start = start.underlying
        let end = end.underlying
        let landing = Self.landing.underlying
        let lift = Self.lift.underlying
        let attack = Self.attack.underlying
        let drawn = drawing(at: time)
        guard from != nil || into else {
            let pressing =
                Easing<Double>.smootherstep(from: start - landing, to: start, at: time)
                * (1 - Easing<Double>.smootherstep(from: end - lift, to: end, at: time))
            let moving =
                Easing<Double>.smootherstep(from: start, to: start + attack, at: time)
                * (1 - Easing<Double>.smootherstep(from: end, to: end + lift, at: time))
            return Acoustics.String.Bow(
                place: place,
                speed: drawn.speed * moving,
                force: drawn.force * pressing,
                rosin: rosin
            )
        }
        var bow = Acoustics.String.Bow(place: place, speed: drawn.speed, force: drawn.force, rosin: rosin)
        if let from {
            let joining = Easing<Double>.smootherstep(from: start, to: start + attack, at: time)
            bow.place = from.place + (place - from.place) * joining
            bow.speed = from.speed + (drawn.speed - from.speed) * joining
            bow.force = from.force + (drawn.force - from.force) * joining
        } else {
            bow.force *= Easing<Double>.smootherstep(from: start - landing, to: start, at: time)
            bow.speed *= Easing<Double>.smootherstep(from: start, to: start + attack, at: time)
        }
        if !into {
            bow.force *= 1 - Easing<Double>.smootherstep(from: end - lift, to: end, at: time)
            bow.speed *= 1 - Easing<Double>.smootherstep(from: end, to: end + lift, at: time)
        }
        return bow
    }
}
