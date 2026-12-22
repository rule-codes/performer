extension Performer {
    public struct Hands: Sendable {
        public var stops: [[Stop]]
        public var plucks: [[Pluck]]
        public var tips: [Acoustics.String.Finger]

        public init(
            stops: [[Stop]],
            plucks: [[Pluck]],
            tips: [Acoustics.String.Finger]
        ) {
            self.stops = stops
            self.plucks = plucks
            self.tips = tips
        }
    }
}

extension Performer.Hands {
    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        for string in sounding.strings.indices.prefix(stops.count) {
            var fingers: [Acoustics.String.Finger] = []
            for slot in [0, 1] {
                var finger: Acoustics.String.Finger?
                for (index, stop) in stops[string].enumerated() where index % 2 == slot && stop.near(at: time) {
                    finger = stop.finger(at: time)
                }
                if let finger { fingers.append(finger) }
            }
            if let pluck = plucks[string].last(where: { $0.near(at: time) }) {
                var tip = tips[string]
                tip.centre = pluck.centre(at: time)
                tip.speed = pluck.speed(at: time)
                fingers.append(tip)
            }
            if fingers.isEmpty, sounding.strings[string].fingers.isEmpty { continue }
            sounding.strings[string].fingers = fingers
        }
    }
}

extension Performer.Hands: Swift.Equatable {}
extension Performer.Hands: Swift.Hashable {}
