#if Stage
    public import Signal

    extension Performer {
        /// An effect at an instant: how loud against the others of its kind, where across the stage from −1 on the left
        /// to 1 on the right, and whether it is outdoors.
        public struct Cue<Effect> {
            public var effect: Effect
            public var time: Time.Duration.Value<Double>
            public var gain: Signal<Double>.Gain
            public var pan: Signal<Double>.Pan
            public var outside: Bool

            public init(_ effect: Effect, at time: Time.Duration.Value<Double>, gain: Signal<Double>.Gain, pan: Signal<Double>.Pan = .middle, outside: Bool = false) {
                self.effect = effect
                self.time = time
                self.gain = gain
                self.pan = pan
                self.outside = outside
            }
        }
    }

    extension Performer.Cue: Sendable where Effect: Sendable {}
#endif
