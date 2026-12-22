internal import Easing
internal import Numeric

extension Performer {
    public struct Stop: Sendable {
        public var kind: Kind
        public var arrive: Time.Duration.Value<Double>
        public var down: Time.Duration.Value<Double>
        public var release: Time.Duration.Value<Double>
        public var leave: Time.Duration.Value<Double>
        public var lift: Time.Duration.Value<Double>
        public var tip: Acoustics.String.Finger
        public var flat: Acoustics.String.Finger
        public var pressed: Space::Space.Length<Space.Physical, Double>
        public var touch: Space::Space.Length<Space.Physical, Double>
        public var laid: Space::Space.Length<Space.Physical, Double>

        public init(
            _ kind: Kind,
            arrive: Time.Duration.Value<Double>,
            down: Time.Duration.Value<Double> = Performer.Stop.pace.down,
            release: Time.Duration.Value<Double>,
            leave: Time.Duration.Value<Double>,
            lift: Time.Duration.Value<Double> = .zero,
            tip: Acoustics.String.Finger,
            flat: Acoustics.String.Finger,
            pressed: Space::Space.Length<Space.Physical, Double>,
            touch: Space::Space.Length<Space.Physical, Double>,
            laid: Space::Space.Length<Space.Physical, Double>
        ) {
            self.kind = kind
            self.arrive = arrive
            self.down = down
            self.release = release
            self.leave = leave
            self.lift = lift
            self.tip = tip
            self.flat = flat
            self.pressed = pressed
            self.touch = touch
            self.laid = laid
        }
    }
}

extension Performer.Stop {
    public static let hover = Space.Physical.metres(0.012)
    public static let pace = (
        down: Time.Duration.seconds(0.085),
        onto: Time.Duration.seconds(0.025),
        relax: Time.Duration.seconds(0.04),
        away: Time.Duration.seconds(0.03)
    )

    public static let landing = (rest: 0.1, laid: 0.7)

    public static let periods = 12.0

    public static func ending(
        start: Time.Duration.Value<Double>,
        held: Time.Duration.Value<Double>,
        next: Time.Duration.Value<Double>?,
        frequency: Frequency.Value<Double>,
        lead: Time.Duration.Value<Double>,
        tail: Time.Duration.Value<Double>
    ) -> (release: Time.Duration.Value<Double>, leave: Time.Duration.Value<Double>, lift: Time.Duration.Value<Double>) {
        let lift = Time.Duration.seconds(periods / frequency.underlying)
        let end = start + held
        guard let next else { return (end, end + tail, lift) }
        let leave = next - lead - lift
        return end + pace.relax <= leave ? (end, leave, lift) : (next, next, .zero)
    }

    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        let from = kind == .ending ? release : arrive
        return time > from && time < leave + lift + Self.pace.away
    }

    public func relaxed(at time: Time.Duration.Value<Double>) -> Double {
        kind == .pressed
            ? Easing<Double>.smootherstep(
                from: release.underlying,
                to: (release + Self.pace.relax).underlying,
                at: time.underlying
            )
            : 1
    }

    public func height(at time: Time.Duration.Value<Double>) -> Space::Space.Length<Space.Physical, Double> {
        let time = time.underlying
        let arrive = arrive.underlying
        let release = release.underlying
        let leave = leave.underlying
        let lift = lift.underlying
        let pressed = pressed.underlying
        let touch = touch.underlying
        let hover = Self.hover.underlying
        let resting = tip.radius.underlying
        let pace = (down: down.underlying, relax: Self.pace.relax.underlying, away: Self.pace.away.underlying)
        let down: Double
        switch kind {
        case .pressed:
            let laid = laid.underlying
            let landed = arrive + pace.down * Self.landing.rest
            let laying = arrive + pace.down * Self.landing.laid
            let pressing = arrive + pace.down
            down =
                time >= release
                ? pressed + (touch - pressed)
                    * Easing<Double>.smootherstep(from: release, to: release + pace.relax, at: time)
                : time < landed
                    ? 0.008 + (resting - 0.008) * Easing<Double>.smootherstep(from: arrive, to: landed, at: time)
                    : time < laying
                        ? resting + (laid - resting) * Easing<Double>.smootherstep(from: landed, to: laying, at: time)
                        : laid + (pressed - laid) * Easing<Double>.smootherstep(from: laying, to: pressing, at: time)

        case .ending:
            down = Self.lie(at: time - release, over: pace.relax, from: hover, resting: resting, touch: touch)

        case .muting:
            down = Self.lie(at: time - arrive, over: pace.down, from: hover, resting: resting, touch: touch)
        }
        guard lift > 0 else {
            let away = Easing<Double>.smootherstep(from: leave, to: leave + pace.away, at: time)
            return Space.Physical.metres(down + (hover - down) * away)
        }
        let unloaded = down + (resting - down) * Easing<Double>.smootherstep(from: leave, to: leave + lift, at: time)
        let away = Easing<Double>.smootherstep(from: leave + lift, to: leave + lift + pace.away, at: time)
        return Space.Physical.metres(unloaded + (hover - unloaded) * away)
    }

    static func lie(at since: Double, over: Double, from: Double, resting: Double, touch: Double) -> Double {
        since < over / 2
            ? from + (resting - from) * Easing<Double>.smootherstep(from: 0, to: over / 2, at: since)
            : resting + (touch - resting) * Easing<Double>.smootherstep(from: over / 2, to: over, at: since)
    }

    public func finger(at time: Time.Duration.Value<Double>) -> Acoustics.String.Finger {
        let relaxed = relaxed(at: time)
        var finger = tip
        finger.width = tip.width + (flat.width - tip.width) * relaxed
        finger.creep = tip.creep * Double.math.pow(flat.creep / tip.creep, relaxed)
        finger.damping = tip.damping + (flat.damping - tip.damping) * relaxed
        finger.contact.push = tip.contact.push + (flat.contact.push - tip.contact.push) * relaxed
        finger.centre = .init(up: height(at: time), across: tip.centre.across)
        finger.speed = .init(
            up: Velocity.amount((height(at: time + 1e-5).underlying - height(at: time - 1e-5).underlying) / 2e-5)
        )
        return finger
    }
}

extension Performer.Stop: Swift.Equatable {}
extension Performer.Stop: Swift.Hashable {}
