extension Performer {
    /// What a player's two hands do on each string of a strung instrument: the stopping fingers that come and go, and
    /// the plucks. Players decide these from their notes; the hands then set the fingers on the strings at each moment.
    public struct Hands: Sendable {
        /// Per string, the stopping hand's fingers, in the order they come.
        public var stops: [[Stop]]
        /// Per string, the plucks, in the order they come.
        public var plucks: [[Pluck]]
        /// Per string, the plucking fingertip held away from it.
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
    /// Sets the fingers on the strings as they are at `time`. Call it before each step. A string carries only the
    /// fingers that are near it: at most one in each of the two slots the stopping fingers take in turn, and the
    /// plucking tip.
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
