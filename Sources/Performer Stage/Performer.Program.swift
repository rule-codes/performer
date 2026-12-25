#if Stage
    extension Performer {
        public struct Program<Effect> {
            public var parts: [Part]
            public var cues: [Cue<Effect>]

            public init(parts: [Part], cues: [Cue<Effect>]) {
                self.parts = parts
                self.cues = cues
            }
        }
    }

    extension Performer.Program: Sendable where Effect: Sendable {}

    extension Performer.Program {
        public func within(_ length: Time.Duration.Value<Double>) -> Self {
            Self(
                parts: parts.map { part in
                    var part = part
                    part.notes = part.notes.filter { $0.start < length }
                    return part
                },
                cues: cues.filter { $0.time < length }
            )
        }

        public var starts: [[Time.Duration.Value<Double>]] {
            parts.map { $0.notes.map(\.start) } + [cues.map(\.time)]
        }
    }

    extension Performer.Program: Swift.Equatable where Effect: Swift.Equatable {}
    extension Performer.Program: Swift.Hashable where Effect: Swift.Hashable {}
#endif
