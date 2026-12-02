internal import Easing
internal import Numeric

extension Performer {
    /// What one finger of the stopping hand does for one note: arrive, press or lie, relax, leave.
    ///
    /// Wherever the finger meets the string or lets it go, it does so at no speed, so the string hears neither: it
    /// comes to rest on the string before it presses, and it takes its weight off the string before it lifts away.
    public struct Stop: Sendable {
        public var kind: Kind
        /// When the finger starts to come down, from the start of the performance.
        public var arrive: Time.Duration.Value<Double>
        /// How long it takes to come down: `pace.down` onto a quiet string, `pace.onto` onto one still ringing.
        public var down: Time.Duration.Value<Double>
        /// When it relaxes and the note ends.
        public var release: Time.Duration.Value<Double>
        /// When it starts to leave the string.
        public var leave: Time.Duration.Value<Double>
        /// How long it takes its weight off the string before it lifts away: zero when it lifts at once, as the next
        /// note on its string is played.
        public var lift: Time.Duration.Value<Double>
        /// The finger pressing with its tip.
        public var tip: Acoustics.String.Finger
        /// The same finger relaxed, lying flat.
        public var flat: Acoustics.String.Finger
        /// How high the tip's centre is when it holds the string down.
        public var pressed: Space::Space.Length<Space.Physical, Double>
        /// How high the flat finger's centre is when it lies on the string.
        public var touch: Space::Space.Length<Space.Physical, Double>
        /// How high the tip's centre is when the string under it has just come to lie on the board.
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
    /// How high the finger hovers before and after touching (chosen).
    public static let hover = Space.Physical.metres(0.012)
    /// How long the finger takes to come down onto a quiet string, onto one still ringing, to relax, and to leave
    /// (chosen). Onto a ringing string it comes down as the note is plucked, as a player's finger does: any slower
    /// and the string sounds the new note before it is plucked.
    public static let pace = (
        down: Time.Duration.seconds(0.085),
        onto: Time.Duration.seconds(0.025),
        relax: Time.Duration.seconds(0.04),
        away: Time.Duration.seconds(0.03)
    )

    /// The parts of `pace.down` by which a pressing finger has come to rest on the string and has laid the string on
    /// the board; it presses in the rest (chosen). Laying the string takes the longest: a string pushed its clearance
    /// down in two of its periods rings, and so does one pinched against the board in a few milliseconds.
    public static let landing = (rest: 0.1, laid: 0.7)

    /// How many of a string's periods a finger takes to take its weight off it: `ease` over four periods leaves the
    /// string ringing about 70 dB under the distance moved.
    public static let periods = 12.0

    /// When a finger ends a note that starts at `start` and is held `held`, on a string whose next note starts at
    /// `next`, and how long it takes to come off a string of `frequency`.
    ///
    /// If the note ends in time, the finger relaxes, lies on the string, and takes its weight off it in time for the
    /// next note's finger to come down `lead` before that note, or `tail` after the note when no note follows. If the
    /// next note comes first, the finger stays until that note is plucked and lifts at once, as players change notes
    /// on one string: the note rings into the next.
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

    /// Whether the finger is at the string at `time`.
    public func near(at time: Time.Duration.Value<Double>) -> Bool {
        let from = kind == .ending ? release : arrive
        return time > from && time < leave + lift + Self.pace.away
    }

    /// How relaxed the finger is at `time`: 0 on its tip, 1 lying flat.
    public func relaxed(at time: Time.Duration.Value<Double>) -> Double {
        kind == .pressed
            ? Easing<Double>.smootherstep(
                from: release.underlying,
                to: (release + Self.pace.relax).underlying,
                at: time.underlying
            )
            : 1
    }

    /// How high the finger's centre is at `time`.
    ///
    /// A pressing finger comes down to rest on the string, lays the string on the board, and only then presses, each
    /// at no speed where it ends, so neither the finger nor the board knocks the string. A finger that lies on the
    /// string comes to rest on it before it presses in. A finger that lifts at once goes straight away; one that lies
    /// takes its weight off the string first, so the string it held down comes back to rest at no speed and does
    /// not ring again.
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

    /// How high a finger is `since` it started to come down from `from` to lie on a string over `over`: it comes to
    /// rest on the string in the first half and presses in to `touch` in the second, at no speed at either end.
    static func lie(at since: Double, over: Double, from: Double, resting: Double, touch: Double) -> Double {
        since < over / 2
            ? from + (resting - from) * Easing<Double>.smootherstep(from: 0, to: over / 2, at: since)
            : resting + (touch - resting) * Easing<Double>.smootherstep(from: over / 2, to: over, at: since)
    }

    /// The finger as it is at `time`: where, how relaxed, and how fast it moves.
    ///
    /// Its contact goes from the tip's to the flat's by interpolating the push; both are given at the same depth
    /// and exponent.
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
