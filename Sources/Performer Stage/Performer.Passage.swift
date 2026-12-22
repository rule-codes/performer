#if Stage
    extension Performer {
        struct Passage: Sendable {
            var start: Double
            var length: Double
            var settle: Double
            var notes: [Performer.Note]
            var course: Int?
            var from: Double = 0
        }
    }

    extension Performer.Passage {
        static let ring = 6.0
        static let fall = 0.5
        static let lead = 0.5
        static let quiet = 1.0
        static let faint = 1e-6

        static func cut(_ notes: [Performer.Note], seconds: Double, alike: Bool = false) -> [Self] {
            var groups: [[Performer.Note]] = []
            var end = -Double.infinity
            for note in notes.sorted(by: { $0.start < $1.start }) {
                if note.start.underlying > end { groups.append([]) }
                groups[groups.index(before: groups.endIndex)].append(note)
                end = Swift.max(end, note.start.underlying + Swift.min(note.held.underlying, ring) + quiet)
            }
            guard alike else {
                return groups.map { group in
                    let start = Swift.max(group[group.startIndex].start.underlying - lead, 0)
                    let released = group.reduce(-Double.infinity) { Swift.max($0, $1.start.underlying + Swift.min($1.held.underlying, ring)) }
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
            return groups.map { group in
                let first = group[group.startIndex].start.underlying
                let start = Swift.max(first - lead, 0)
                let led = first - start < lead ? first - start : lead
                let notes = group.map { note in
                    var note = note
                    note.start = Time.Duration.seconds(led + (note.start.underlying - first))
                    return note
                }
                let released = notes.reduce(-Double.infinity) { Swift.max($0, $1.start.underlying + Swift.min($1.held.underlying, ring)) }
                return Self(start: start, length: Swift.min(released + ring, seconds - start), settle: released, notes: notes)
            }
        }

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
