internal import Easing
internal import Numeric

extension Performer {
    public struct Stroke: Hashable, Sendable {
        public var start: Time.Duration.Value<Double>
        public var end: Time.Duration.Value<Double>
        public var place: Space::Space.Length<Space.Physical, Double>
        public var speed: Velocity.Value<Double>
        public var force: Force.Value<Double>
        public var rosin: Acoustics.String.Rosin
        public var swell: Swell?
        public var from: Acoustics.String.Bow?
        public var into: Bool
        public var rise: Time.Duration.Value<Double>
        public var ending: Ending
        public var wander: Performer.Wander?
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
    public static let landing = Time.Duration.seconds(0.015)
    public static let attack = Time.Duration.seconds(0.04)
    public static let lift = Time.Duration.seconds(0.03)
    public static let stopping = (slowing: Time.Duration.seconds(0.08), resting: Time.Duration.seconds(0.12))
    public static let standing = 0.15

    var gone: Time.Duration.Value<Double> {
        into ? end : ending == .stopped ? end + Self.stopping.resting + Self.lift : end + Self.lift
    }

    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        time >= start - (from == nil ? Self.landing : .zero) && time < gone
    }

    public static let unrest = (speed: 0.08, force: 0.03, place: 0.06, rate: 1.3)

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
        let harder = faster / away(at: time) * (1 + Self.unrest.force * wander.value(at: time, rate: rate, channel: 2))
        return (drawn.speed * faster, drawn.force * harder)
    }

    func away(at time: Double) -> Double {
        guard let wander else { return 1 }
        return 1 + Self.unrest.place * wander.value(at: time, rate: Self.unrest.rate, channel: 3)
    }

    func touching(at time: Double, bridge length: Double) -> Space::Space.Length<Space.Physical, Double> {
        guard wander != nil else { return place }
        return Space.Physical.metres(length - (length - place.underlying) * away(at: time))
    }

    static func pressing(_ share: Double) -> Double { standing + (1 - standing) * share.magnitude }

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
