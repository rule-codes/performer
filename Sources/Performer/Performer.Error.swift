extension Performer {
    public enum Error: Swift.Error, Hashable {
        case uncountable
        case unreachable
        case instrument(Instrument.Error)
    }
}

extension Performer {
    package static func counted(_ value: Double) throws(Performer.Error) -> Int {
        guard let count = Int(exactly: value.rounded()), count >= -0x20_0000_0000_0000, count <= 0x20_0000_0000_0000 else { throw .uncountable }
        return count
    }

    static func steps(lasting duration: Double, every interval: Double) throws(Performer.Error) -> Int {
        guard interval > 0 else { throw .uncountable }
        let steps = try counted(duration / interval)
        return steps < 0 ? 0 : steps
    }

    static func keeping(_ keep: Cardinal) throws(Performer.Error) -> Int {
        let keep = Int(clamping: keep)
        guard keep <= 0x20_0000_0000_0000 else { throw .uncountable }
        return keep < 1 ? 1 : keep
    }

    package static func add(_ value: Double, to sound: inout [Double], at place: Int) {
        if place >= 0, place < sound.count { sound[place] += value }
    }

    static func kept(of steps: Int, every keep: Int) -> Int { steps > 0 ? (steps - 1) / keep + 1 : 0 }
}
