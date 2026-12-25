internal import Easing
internal import Numeric
internal import Standard_Library_Extensions

extension Performer.Trumpeter {
    public struct Breath: Hashable, Sendable {
        public let start: Time.Duration.Value<Double>
        public let end: Time.Duration.Value<Double>
        public let frequency: Frequency.Value<Double>
        public let strength: Double
        public let swell: Double
        public let vibrato: Double
        public let tongue: Tongue
        let wander: Performer.Wander

        init(
            _ note: Performer.Note,
            sounding frequency: Frequency.Value<Double>,
            before next: Performer.Note?
        ) {
            let start = note.start.underlying
            var end = start + Swift.max(note.held.underlying, Self.least)
            if let next { end = Swift.min(end, next.start.underlying - (next.slurred ? 0 : Self.gap)) }
            self.start = note.start
            self.end = Time.Duration.seconds(Swift.max(end, start + Self.fall))
            self.frequency = frequency
            self.strength = Swift.min(Swift.max(note.strength, 0), 1)
            self.swell = note.swell
            self.vibrato = note.vibrato ?? 0
            self.tongue = note.slurred ? .slurred : .struck
            self.wander = Performer.Wander(for: note, string: 0)
        }
    }
}

extension Performer.Trumpeter.Breath {
    static let lead = 0.015
    static let least = 0.05
    static let gap = 0.04
    static let fall = 0.03
    static let settling = (soft: 0.45, strength: -0.75, time: 0.08)
    static let unsteady = (cents: 6.0, breath: 0.04, rate: 3.0)
    static let scooped = (cents: -100.0, time: 0.03)
    static let shaking = (rate: 5.5, delay: 0.25, widen: 0.3)

    static func rise(_ tongue: Performer.Trumpeter.Tongue) -> Double { tongue == .struck ? Instrument.Trumpet.tongue.underlying : 0.002 }

    var span: Range<Double> { Swift.max(start.underlying - Self.lead, 0)..<(end.underlying + Self.fall) }

    func pressure(of trumpet: Instrument.Trumpet, at time: Double) -> Pressure.Value<Double> {
        let from = span.lowerBound
        let struck = Easing<Double>.smoothstep(from: from, to: from + Self.rise(tongue), at: time)
        let closing = 1 - Easing<Double>.smoothstep(from: end.underlying, to: end.underlying + Self.fall, at: time)
        let push = Self.settling.soft + Self.settling.strength * strength
        let settled = 1 + push * Double.math.exp(-(time - from) / Self.settling.time)
        let unsteady = 1 + Self.unsteady.breath * wander.value(at: time, rate: Self.unsteady.rate, channel: 2)
        let along = Swift.min(Swift.max((time - from) / (end.underlying - from), 0), 1)
        let crest = Swift.min(Swift.max(strength + swell, 0), 1)
        let blown = strength.interpolated(to: crest, at: Double.math.sin(Double.pi * along))
        return trumpet.breath(for: frequency, strength: blown) * (struck * closing * settled * unsteady)
    }

    func bent(at time: Double) -> Double {
        var astray = Self.unsteady.cents * wander.value(at: time, rate: Self.unsteady.rate, channel: 1)
        if tongue == .struck { astray += Self.scooped.cents * Double.math.exp(-(time - span.lowerBound) / Self.scooped.time) }
        guard vibrato != 0 else { return astray }
        let from = start.underlying + Self.shaking.delay
        let widened = Easing<Double>.smootherstep(from: from, to: from + Self.shaking.widen, at: time)
        return astray + vibrato * widened * Double.math.sin(2 * Double.pi * Self.shaking.rate * (time - from))
    }
}
