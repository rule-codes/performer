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
            var groups: [(opening: Double, notes: [Performer.Note])] = []
            var end = -Double.infinity
            for note in notes.sorted(by: { $0.start < $1.start }) {
                if !(note.start.underlying > end), var group = groups.popLast() {
                    group.notes.append(note)
                    groups.append(group)
                } else {
                    groups.append((note.start.underlying, [note]))
                }
                end = Swift.max(end, note.start.underlying + Swift.min(note.held.underlying, ring) + quiet)
            }
            guard alike else {
                return groups.map { group in
                    let start = Swift.max(group.opening - lead, 0)
                    let released = group.notes.reduce(-Double.infinity) { Swift.max($0, $1.start.underlying + Swift.min($1.held.underlying, ring)) }
                    return Self(
                        start: start,
                        length: Swift.min(released + ring, seconds) - start,
                        settle: released - start,
                        notes: group.notes.map { note in
                            var note = note
                            note.start = Time.Duration.seconds(note.start.underlying - start)
                            return note
                        }
                    )
                }
            }
            return groups.map { group in
                let first = group.opening
                let start = Swift.max(first - lead, 0)
                let led = first - start < lead ? first - start : lead
                let notes = group.notes.map { note in
                    var note = note
                    note.start = Time.Duration.seconds(led + (note.start.underlying - first))
                    return note
                }
                let released = notes.reduce(-Double.infinity) { Swift.max($0, $1.start.underlying + Swift.min($1.held.underlying, ring)) }
                return Self(start: start, length: Swift.min(released + ring, seconds - start), settle: released, notes: notes)
            }
        }

        static func add(_ sound: [Double], to channel: inout [Double], at start: Int) {
            for (index, value) in sound.enumerated() { Performer.add(value, to: &channel, at: start &+ index) }
        }

        func lay(_ ears: [[Double]], on channels: inout [[Double]], hertz: Double) throws(Performer.Error) {
            let from = try Performer.counted(start * hertz)
            let falling = Self.fall * hertz
            for ear in channels.indices where ear < ears.count {
                let sound = ears[ear]
                for (index, value) in sound.enumerated() {
                    Performer.add(value * Swift.min((Double(sound.count) - Double(index)) / falling, 1), to: &channels[ear], at: from &+ index)
                }
            }
        }
    }
#endif
