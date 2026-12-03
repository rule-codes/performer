internal import Easing

extension Performer {
    /// A slow, smooth unrest: a value near zero that drifts in time and never repeats, the same each time for the
    /// same seed. A hand that holds a bow or shakes a finger is never still; this is how far it is off at a moment.
    ///
    /// WHY: nothing a player holds is ever steady (Woodhouse 2014, "The acoustics of the violin: a review", Rep.
    /// Prog. Phys. 77, §5.2). A bow at one speed and force for seconds gives a tone no recorded note has: every
    /// partial at one level, the pitch on one line.
    public struct Wander: Hashable, Sendable {
        /// What makes this unrest this one.
        public var seed: UInt64

        public init(seed: UInt64) {
            self.seed = seed
        }
    }
}

extension Performer.Wander {
    /// The unrest of something that happens at `time` on `string`: no two notes share one.
    init(at time: Time.Duration.Value<Double>, string: Int) {
        self.init(seed: Self.mixed(time.underlying.bitPattern ^ (UInt64(truncatingIfNeeded: string) &* 0x9E37_79B9_7F4A_7C15)))
    }

    /// SplitMix64's finaliser (Steele, Lea and Flood 2014, "Fast splittable pseudorandom number generators"): bits
    /// in, bits out, with nothing of the one seen in the other.
    static func mixed(_ value: UInt64) -> UInt64 {
        var mixed = value &+ 0x9E37_79B9_7F4A_7C15
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// A value from −1 to 1 that belongs to whole number `index` on `channel`.
    func draw(_ index: Int, channel: UInt64) -> Double {
        let bits = Self.mixed(seed ^ Self.mixed(UInt64(bitPattern: Int64(index)) ^ (channel &* 0xD6E8_FEB8_6659_FD93)))
        return Double(bits >> 11) / Double(1 << 52) - 1
    }

    /// The unrest at `time`, from about −1 to 1, changing about `rate` times a second, on `channel`: each channel is
    /// its own unrest. Two layers, the second twice as fast and half as large, eased between draws.
    public func value(at time: Double, rate: Double, channel: UInt64) -> Double {
        var sum = 0.0
        for (layer, size) in [(1.0, 2.0 / 3), (2.0, 1.0 / 3)] {
            let along = time * rate * layer
            let whole = along.rounded(.down)
            let index = Int(whole)
            let eased = Easing<Double>.smootherstep(from: 0, to: 1, at: along - whole)
            let before = draw(index, channel: channel &+ UInt64(layer))
            let after = draw(index + 1, channel: channel &+ UInt64(layer))
            sum += size * (before + (after - before) * eased)
        }
        return sum
    }
}
