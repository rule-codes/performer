internal import Easing

extension Performer {
    public struct Wander: Hashable, Sendable {
        public var seed: UInt64

        public init(seed: UInt64) {
            self.seed = seed
        }
    }
}

extension Performer.Wander {
    init(at time: Time.Duration.Value<Double>, string: Int, more: [UInt64] = []) {
        let first = Self.mixed(time.underlying.bitPattern ^ (UInt64(truncatingIfNeeded: string) &* 0x9E37_79B9_7F4A_7C15))
        self.init(seed: more.reduce(first) { Self.mixed($0 ^ $1) })
    }

    init(for note: Performer.Note, string: Int) {
        self.init(at: note.start, string: string, more: [note.held.underlying.bitPattern, note.strength.bitPattern])
    }

    static func mixed(_ value: UInt64) -> UInt64 {
        var mixed = value &+ 0x9E37_79B9_7F4A_7C15
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    func draw(_ index: Int, channel: UInt64) -> Double {
        let bits = Self.mixed(seed ^ Self.mixed(UInt64(bitPattern: Int64(index)) ^ (channel &* 0xD6E8_FEB8_6659_FD93)))
        return Double(bits >> 11) / Double(1 << 52) - 1
    }

    public func value(at time: Double, rate: Double, channel: UInt64) -> Double {
        var sum = 0.0
        for (layer, offset, size) in [(1.0, 1 as UInt64, 2.0 / 3), (2.0, 2, 1.0 / 3)] {
            let along = time * rate * layer
            let whole = along.rounded(.down)
            guard let index = Int(exactly: whole) ?? Int(exactly: whole.truncatingRemainder(dividingBy: 0x1p62)) else { return .nan }
            let eased = Easing<Double>.smootherstep(from: 0, to: 1, at: along - whole)
            let before = draw(index, channel: channel &+ offset)
            let after = draw(index &+ 1, channel: channel &+ offset)
            sum += size * (before + (after - before) * eased)
        }
        return sum
    }
}
