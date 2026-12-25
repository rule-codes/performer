#if Stage
    public import Signal

    extension Performer {
        public struct Part: Sendable {
            public var player: Player
            public var notes: [Note]
            public var pan: Signal<Double>.Pan
            public var gain: Signal<Double>.Gain

            public init(_ player: Player, _ notes: [Note], pan: Signal<Double>.Pan, gain: Signal<Double>.Gain) {
                self.player = player
                self.notes = notes
                self.pan = pan
                self.gain = gain
            }
        }
    }

    extension Performer.Part: Swift.Equatable {}
    extension Performer.Part: Swift.Hashable {}
#endif
