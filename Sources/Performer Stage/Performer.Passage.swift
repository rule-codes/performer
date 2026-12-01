#if Stage
    extension Performer {
        /// A stretch of a part played from silence: its notes, timed from its start.
        struct Passage: Sendable {
            var start: Double
            var length: Double
            var notes: [Performer.Note]
        }
    }

    extension Performer.Passage {
        /// How long a passage rings on past its last note, which is also the silence at which a part is cut, the fall to
        /// silence at its end, and the silence before its first note: chosen, longer than the lute's strings ring.
        static let ring = 6.0
        static let fall = 0.5
        static let lead = 0.5

        /// `notes` cut where nothing has sounded for `ring`, none lasting past `seconds`.
        static func cut(_ notes: [Performer.Note], seconds: Double) -> [Self] {
            var groups: [[Performer.Note]] = []
            var end = -Double.infinity
            for note in notes.sorted(by: { $0.start < $1.start }) {
                if note.start.underlying > end { groups.append([]) }
                groups[groups.index(before: groups.endIndex)].append(note)
                end = Swift.max(end, note.start.underlying + Swift.min(note.held.underlying, ring) + ring)
            }
            return groups.map { group in
                let start = Swift.max((group.first?.start.underlying ?? 0) - lead, 0)
                let until = group.map { $0.start.underlying + Swift.min($0.held.underlying, ring) + ring }.max() ?? start
                return Self(
                    start: start,
                    length: Swift.min(until, seconds) - start,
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
