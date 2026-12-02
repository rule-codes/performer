#if Stage
    extension Performer {
        /// A stretch of a part played from silence: its notes, timed from its start.
        struct Passage: Sendable {
            var start: Double
            var length: Double
            /// When its last note is let go, from its start: once it is as good as silent after this, it need not be
            /// played on.
            var settle: Double
            var notes: [Performer.Note]
        }
    }

    extension Performer.Passage {
        /// How long a passage may ring on past its last note, the fall to silence at its end, and the silence before
        /// its first note: chosen, longer than the lute's strings ring.
        static let ring = 6.0
        static let fall = 0.5
        static let lead = 0.5
        /// How long no note is held before a part is cut: chosen. The passage before rings on over the next one's
        /// start, each on an instrument of its own, so a part of short figures is many short passages, each played
        /// on a core of its own and kept apart from the others.
        static let quiet = 1.0

        /// `notes` cut where no note has been held for `quiet`, none lasting past `seconds`.
        static func cut(_ notes: [Performer.Note], seconds: Double) -> [Self] {
            var groups: [[Performer.Note]] = []
            var end = -Double.infinity
            for note in notes.sorted(by: { $0.start < $1.start }) {
                if note.start.underlying > end { groups.append([]) }
                groups[groups.index(before: groups.endIndex)].append(note)
                end = Swift.max(end, note.start.underlying + Swift.min(note.held.underlying, ring) + quiet)
            }
            return groups.map { group in
                let start = Swift.max((group.first?.start.underlying ?? 0) - lead, 0)
                let released = group.map { $0.start.underlying + Swift.min($0.held.underlying, ring) }.max() ?? start
                return Self(
                    start: start,
                    length: Swift.min(released + ring, seconds) - start,
                    settle: released - start,
                    notes: group.map { note in
                        var note = note
                        note.start = Time.Duration.seconds(note.start.underlying - start)
                        return note
                    }
                )
            }
        }

        /// Adds what each ear heard of the passage to `channels`, `hertz` ticks a second.
        func lay(_ ears: [[Double]], on channels: inout [[Double]], hertz: Double) {
            let from = Int((start * hertz).rounded())
            let falling = Self.fall * hertz
            for (ear, sound) in ears.enumerated() {
                for (index, value) in sound.enumerated() where from + index < channels[ear].count {
                    channels[ear][from + index] += value * Swift.min(Double(sound.count - index) / falling, 1)
                }
            }
        }
    }
#endif
