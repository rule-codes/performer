#if Stage
    extension Performer {
        /// What is played and heard on a stage: the parts, and the effects beside them, each at its instant.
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
        /// The program with only the notes and effects that start within `length`.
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

        /// When every note and effect starts: each part's notes, then the effects.
        public var starts: [[Time.Duration.Value<Double>]] {
            parts.map { $0.notes.map(\.start) } + [cues.map(\.time)]
        }
    }
#endif
