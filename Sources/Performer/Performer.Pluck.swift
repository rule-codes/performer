internal import Easing
extension Performer {
    /// The path of a fingertip that plucks: it comes to rest against the string, draws it across, and lifts off at the
    /// note, so the string slips from under it at that moment. It meets the string at no speed, so the string sounds
    /// only once it is let go.
    public struct Pluck: Hashable, Sendable {
        /// When the tip lifts and the string is let go, from the start of the performance.
        public var time: Time.Duration.Value<Double>
        /// How far the tip's path runs on across the string, from 0.5 mm in from `beside`. It carries the string from
        /// where it first rests against it to the path's end.
        public var depth: Space::Space.Length<Space.Physical, Double>
        /// How high the string lies where it is plucked: zero for an open string, lower for a stopped one.
        public var rest: Space::Space.Length<Space.Physical, Double>
        /// The fingertip's radius.
        public var radius: Space::Space.Length<Space.Physical, Double>

        public init(
            at time: Time.Duration.Value<Double>,
            depth: Space::Space.Length<Space.Physical, Double>,
            rest: Space::Space.Length<Space.Physical, Double> = .zero,
            radius: Space::Space.Length<Space.Physical, Double>
        ) {
            precondition(radius > Self.ride, "the tip must reach down to the string")
            self.time = time
            self.depth = depth
            self.rest = rest
            self.radius = radius
        }
    }
}

extension Performer.Pluck {
    /// How long before the note the tip starts to draw (chosen).
    public static let lead = Time.Duration.seconds(0.060)
    /// How fast the tip lifts away (chosen).
    public static let lift = Velocity.amount(1.0)
    /// How far above the string the tip's centre rides (chosen).
    public static let ride = Space.Physical.metres(0.003)
    /// How far to the side the tip's centre starts: just clear of the string.
    public static let beside = Space.Physical.metres(0.0075)
    /// How long after the note the hand is still near.
    public static let after = Time.Duration.seconds(0.060)

    /// How long the tip takes to come from `beside` to rest against the string (chosen).
    public static let approach = Time.Duration.seconds(0.012)
    /// How long the tip holds the string at the far end of the draw, before it lifts (chosen).
    public static let hold = Time.Duration.seconds(0.008)

    /// Whether the hand is at the string at `time`.
    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        time >= self.time - Self.lead && time < self.time + Self.after
    }

    /// Across the string, where the tip's centre is when it rests against the resting string, where it ends the
    /// draw, and where it starts, `beside` the string.
    var path: (start: Double, touch: Double, end: Double) {
        let radius = radius.underlying
        let ride = Self.ride.underlying
        let end = -Self.beside.underlying + 0.0005 + depth.underlying
        let touch = Swift.min(-(radius * radius - ride * ride).squareRoot(), end)
        return (Swift.min(-Self.beside.underlying, touch), touch, end)
    }

    /// When the tip comes, rests against the string, and has drawn it the whole way, in seconds.
    var times: (start: Double, touch: Double, end: Double) {
        let note = time.underlying
        let start = note - Self.lead.underlying
        return (start, start + Self.approach.underlying, note - Self.hold.underlying)
    }

    /// Where the tip's centre is at `time`.
    public func centre(at time: Time.Duration.Value<Double>) -> Acoustics.String.Offset<Space::Space.Measure<1, Space.Physical>> {
        let time = time.underlying
        let path = path
        let times = times
        let across =
            time < times.touch
            ? path.start + (path.touch - path.start)
                * Easing<Double>.smootherstep(from: times.start, to: times.touch, at: time)
            : path.touch + (path.end - path.touch)
                * Easing<Double>.smootherstep(from: times.touch, to: times.end, at: time)
        return .init(
            up: Space.Physical.metres(
                rest.underlying + Self.ride.underlying + Swift.max(time - self.time.underlying, 0)
                    * Self.lift.underlying
            ),
            across: Space.Physical.metres(across)
        )
    }

    /// How fast the tip's centre moves at `time`.
    public func speed(at time: Time.Duration.Value<Double>) -> Acoustics.String.Offset<Velocity> {
        let time = time.underlying
        let path = path
        let times = times
        let across =
            time < times.touch
            ? (path.touch - path.start)
                * Easing<Double>.Slope.smootherstep(from: times.start, to: times.touch, at: time)
            : (path.end - path.touch)
                * Easing<Double>.Slope.smootherstep(from: times.touch, to: times.end, at: time)
        return .init(up: time > self.time.underlying ? Self.lift : .zero, across: Velocity.amount(across))
    }
}
