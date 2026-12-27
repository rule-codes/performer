internal import Easing
extension Performer {
    public struct Pluck: Hashable, Sendable {
        public var time: Time.Duration.Value<Double>
        public var depth: Space::Space.Length<Space.Physical, Double>
        public var rest: Space::Space.Length<Space.Physical, Double>
        public let radius: Space::Space.Length<Space.Physical, Double>

        public init(
            at time: Time.Duration.Value<Double>,
            depth: Space::Space.Length<Space.Physical, Double>,
            rest: Space::Space.Length<Space.Physical, Double> = .zero,
            radius: Space::Space.Length<Space.Physical, Double>
        ) throws(Performer.Error) {
            guard radius > Self.ride else { throw .unreachable }
            self.time = time
            self.depth = depth
            self.rest = rest
            self.radius = radius
        }
    }
}

extension Performer.Pluck {
    public static let lead = Time.Duration.seconds(0.060)
    public static let lift = Velocity.amount(1.0)
    public static let ride = Space.Physical.metres(0.003)
    public static let beside = Space.Physical.metres(0.0075)
    public static let after = Time.Duration.seconds(0.060)

    public static let approach = Time.Duration.seconds(0.012)
    public static let hold = Time.Duration.seconds(0.008)

    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        time >= self.time - Self.lead && time < self.time + Self.after
    }

    var path: (start: Double, touch: Double, end: Double) {
        let radius = radius.underlying
        let ride = Self.ride.underlying
        let touch = -(radius * radius - ride * ride).squareRoot()
        return (Swift.min(-Self.beside.underlying, touch), touch, touch + Swift.max(depth.underlying, 0))
    }

    var times: (start: Double, touch: Double, end: Double) {
        let note = time.underlying
        let start = note - Self.lead.underlying
        return (start, start + Self.approach.underlying, note - Self.hold.underlying)
    }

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
