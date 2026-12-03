internal import Easing
internal import Numeric

extension Performer {
    /// One bow stroke on one string for one note: the bow is set down on the string, drawn, and stopped.
    ///
    /// The bow comes down at no speed and presses fully before it moves, then gathers speed evenly. At the end it
    /// slows to rest on the string, lightening as it slows, and lifts a moment later; a stroke that lets the string
    /// ring lifts while it is still drawn. A note joined onto another takes the bow over as it is.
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
        /// How long the bow takes to reach its speed from rest.
        public var rise: Time.Duration.Value<Double>
        /// How the stroke ends when no note is joined onto it.
        public var ending: Ending
        /// The unrest of the arm that draws it; nil for a bow drawn dead even.
        public var wander: Performer.Wander?
        /// When the swell starts and ends, for a note drawn in several bows; nil for the stroke's own start and end.
        public var swelling: ClosedRange<Time.Duration.Value<Double>>?

        public init(
            start: Time.Duration.Value<Double>,
            end: Time.Duration.Value<Double>,
            place: Space::Space.Length<Space.Physical, Double>,
            speed: Velocity.Value<Double>,
            force: Force.Value<Double>,
            rosin: Acoustics.String.Rosin = .init(),
            swell: Swell? = nil,
            from: Acoustics.String.Bow? = nil,
            into: Bool = false,
            rise: Time.Duration.Value<Double> = Performer.Stroke.attack,
            ending: Ending = .stopped,
            wander: Performer.Wander? = nil,
            swelling: ClosedRange<Time.Duration.Value<Double>>? = nil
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
            self.rise = rise
            self.ending = ending
            self.wander = wander
            self.swelling = swelling
        }
    }
}

extension Performer.Stroke {
    /// How long before the bow moves it comes down onto the string (chosen).
    public static let landing = Time.Duration.seconds(0.015)
    /// How long the bow takes to reach its speed when nothing says otherwise, and to go from one joined note's bow
    /// to the next's (chosen).
    public static let attack = Time.Duration.seconds(0.04)
    /// How long before the end the bow starts to lift, and how long it slows after (chosen).
    public static let lift = Time.Duration.seconds(0.03)
    /// How long before the end a bow that stops on the string starts to slow, and how long it rests there before it
    /// lifts (chosen).
    public static let stopping = (slowing: Time.Duration.seconds(0.08), resting: Time.Duration.seconds(0.12))
    /// The share of its force a bow presses with once it has come to rest on the string at a note's end (chosen):
    /// it slows and lightens together, as an arm does that stops.
    public static let standing = 0.15

    /// When the bow has left the string.
    var gone: Time.Duration.Value<Double> {
        into ? end : ending == .stopped ? end + Self.stopping.resting + Self.lift : end + Self.lift
    }

    /// Whether the bow is on or near the string at `time`.
    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        time >= start - (from == nil ? Self.landing : .zero) && time < gone
    }

    /// How far the arm's unrest moves the bow's speed, its force and its place, as shares either way, and how many
    /// times a second it changes (chosen, to fit: a recorded violin note held without vibrato moves 3 to 5 dB in
    /// level and 3 to 17 dB in each partial over seconds).
    public static let unrest = (speed: 0.08, force: 0.03, place: 0.06, rate: 1.3)

    /// The speed and force the bow is drawn with at `time`, before it lands or lifts: its own, or on the way to
    /// `swell` and back, moved by the arm's unrest.
    func drawing(at time: Double) -> (speed: Velocity.Value<Double>, force: Force.Value<Double>) {
        var drawn = (speed: speed, force: force)
        if let swell {
            let over = swelling ?? start...end
            let along = Swift.min(Swift.max((time - over.lowerBound.underlying) / (over.upperBound - over.lowerBound).underlying, 0), 1)
            let rise = Double.math.sin(Double.pi * along)
            drawn = (speed + (swell.speed - speed) * rise, force + (swell.force - force) * rise)
        }
        guard let wander else { return drawn }
        let rate = Self.unrest.rate
        let faster = 1 + Self.unrest.speed * wander.value(at: time, rate: rate, channel: 1)
        // WHY: the most force a string takes grows with the bow's speed and falls with its distance from the bridge.
        // The arm keeps its share of it, so the force follows both; only a small part of it strays alone.
        let harder = faster / away(at: time) * (1 + Self.unrest.force * wander.value(at: time, rate: rate, channel: 2))
        return (drawn.speed * faster, drawn.force * harder)
    }

    /// How far from the bridge the arm's unrest has the hair at `time`, as a share of its own distance.
    func away(at time: Double) -> Double {
        guard let wander else { return 1 }
        return 1 + Self.unrest.place * wander.value(at: time, rate: Self.unrest.rate, channel: 3)
    }

    /// Where the hair touches the string at `time`: its own place, moved by the arm's unrest toward and away from
    /// the bridge, which `length` from the nut is.
    func touching(at time: Double, bridge length: Double) -> Space::Space.Length<Space.Physical, Double> {
        guard wander != nil else { return place }
        return Space.Physical.metres(length - (length - place.underlying) * away(at: time))
    }

    /// The share of its force a stopping bow presses with when it still moves at `share` of its speed.
    static func pressing(_ share: Double) -> Double { standing + (1 - standing) * share.magnitude }

    /// The bow as it is at `time`, or nil once it has left.
    ///
    /// Its speed goes from where it starts (rest, or the bow of the note before) to its own over the start, and at
    /// the end to rest, unless a note is joined on.
    public func bow(at time: Time.Duration.Value<Double>) -> Acoustics.String.Bow? {
        guard near(at: time) else { return nil }
        let time = time.underlying
        let start = start.underlying
        let end = end.underlying
        let drawn = drawing(at: time)
        var place = place
        var speed: Velocity.Value<Double>
        var force: Force.Value<Double>
        if let from {
            let joining = Easing<Double>.smootherstep(from: start, to: start + Self.attack.underlying, at: time)
            place = from.place + (place - from.place) * joining
            speed = from.speed + (drawn.speed - from.speed) * joining
            force = from.force + (drawn.force - from.force) * joining
        } else {
            // WHY: a string speaks soonest under a bow that gathers speed evenly (Guettler 2002, "On the creation of
            // the Helmholtz motion in bowed strings"), so the speed rises along a straight line.
            let moving = Swift.min(Swift.max((time - start) / rise.underlying, 0), 1)
            let landed = Easing<Double>.smootherstep(from: start - Self.landing.underlying, to: start, at: time)
            speed = drawn.speed * moving
            force = drawn.force * landed
        }
        guard !into else { return Acoustics.String.Bow(place: place, speed: speed, force: force, rosin: rosin) }
        switch ending {
        case .lifted:
            let lift = Self.lift.underlying
            force *= (1 - Easing<Double>.smootherstep(from: end - lift, to: end, at: time))
            speed *= (1 - Easing<Double>.smootherstep(from: end, to: end + lift, at: time))

        case .stopped:
            let slowing = Swift.min(Self.stopping.slowing.underlying, (end - start) / 2)
            let rested = end + Self.stopping.resting.underlying
            let moving = 1 - Easing<Double>.smootherstep(from: end - slowing, to: end, at: time)
            speed *= moving
            force *= Self.pressing(moving) * (1 - Easing<Double>.smootherstep(from: rested, to: rested + Self.lift.underlying, at: time))
        }
        return Acoustics.String.Bow(place: place, speed: speed, force: force, rosin: rosin)
    }
}
