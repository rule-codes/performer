extension Performer {
    struct Ear {
        var kept: [Double] = []
        var recent: [Double]
        var place = 0

        init(keeping count: Int, over taps: Int) {
            self.recent = [Double](repeating: 0, count: taps)
            self.kept.reserveCapacity(count)
        }
    }
}

extension Performer.Ear {
    mutating func hear(_ sound: Double) {
        recent[place] = sound
        place = place &+ 1 == recent.count ? 0 : place &+ 1
    }

    mutating func keep(through taps: [Double]) {
        var sum = 0.0
        var from = place
        for tap in taps {
            from = from == 0 ? recent.count &- 1 : from &- 1
            sum += tap * recent[from]
        }
        kept.append(sum)
    }

    func kept(of count: Int) -> [Double] {
        var heard = kept
        while heard.count < count { heard.append(0) }
        return heard
    }
}
