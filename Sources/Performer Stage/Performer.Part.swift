#if Stage
    public import Signal

    extension Performer {
        /// One player's notes, where the player sits across the stage and what the part is scaled by.
        public struct Part: Sendable {
            public var player: Player
            public var notes: [Note]
            /// From −1 on the left to 1 on the right.
            public var pan: Signal<Double>.Pan
            /// From pascals at a metre to the level wanted.
            public var gain: Signal<Double>.Gain

            public init(_ player: Player, _ notes: [Note], pan: Signal<Double>.Pan, gain: Signal<Double>.Gain) {
                self.player = player
                self.notes = notes
                self.pan = pan
                self.gain = gain
            }
        }
    }
#endif
