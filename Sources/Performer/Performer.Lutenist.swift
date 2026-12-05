internal import Dependency

extension Performer {
    /// A lute player: each note goes to the highest course that reaches it, stopped by a fingertip just behind its
    /// fret, and both strings of the course are caught by one fingertip and let go a moment apart. A note rings until
    /// it is held out or the next note on its course is played; an open note that the next one takes over needs no
    /// finger to end it.
    public struct Lutenist: Sendable {
        public let lute: Instrument.Lute
        public let hands: Hands

        /// The lutenist playing `score` as the rules perform it.
        public init(_ score: some Performer.Score, on lute: Instrument.Lute = .init(), rules: Rules = .init()) {
            self.init(rules.perform(score), on: lute)
        }

        /// The lutenist playing `notes` as they are.
        public init(_ notes: [Note], on lute: Instrument.Lute = .init()) {
            self.lute = lute
            let courses = lute.courses
            let strings = lute.strung
            let tuning = Dependency.Scope.current[Instrument.Tuning.self]
            var stops = [[Stop]](repeating: [], count: strings.count)
            var plucks = [[Pluck]](repeating: [], count: strings.count)
            let played = notes.sorted { $0.start < $1.start }.map { note in
                (
                    note: note,
                    course: note.pitch.map { pitch in courses.lastIndex { $0 <= pitch } ?? 0 } ?? courses.endIndex - 1
                )
            }
            var ringing = Set<Int>()
            for (index, one) in played.enumerated() {
                let note = one.note
                let next = played.dropFirst(index + 1).first { $0.course == one.course }?.note.start
                let raised = note.pitch.map { Double($0.semitones.advanced(by: -(courses[one.course]).semitones)) } ?? 0
                let stopped = note.pitch != nil && raised > 0.5
                let place = stopped ? lute.place(raising: raised, on: Cardinal(UInt(one.course))) : Self.lying
                let kind: Stop.Kind = note.pitch == nil ? .muting : stopped ? .pressed : .ending
                let ending = Stop.ending(
                    start: note.start,
                    held: note.held,
                    next: next,
                    frequency: courses[one.course].frequency(in: tuning),
                    lead: Self.lead,
                    tail: Self.tail
                )
                let onto = ringing.contains(one.course)
                if ending.lift > .zero { ringing.remove(one.course) } else { ringing.insert(one.course) }
                let sag = Space.Physical.metres(
                    stopped
                        ? -Instrument.Lute.clearance(at: place).underlying * Self.hand.underlying
                            / (lute.length.underlying - place.underlying)
                        : 0
                )
                for (order, string) in strings.indices.filter({ strings[$0].course == one.course }).enumerated() {
                    if kind != .ending || ending.lift > .zero {
                        stops[string].append(
                            Stop(
                                kind,
                                arrive: note.start - (onto ? Stop.pace.onto : Self.lead),
                                down: onto ? Stop.pace.onto : Stop.pace.down,
                                release: ending.release,
                                leave: ending.leave,
                                lift: ending.lift,
                                tip: lute.fingertip(at: place, centre: .zero),
                                flat: Instrument.Lute.flat(at: place, centre: .zero),
                                pressed: Instrument.Lute.pressed(at: place),
                                touch: Self.touch,
                                laid: lute.laid(at: place)
                            )
                        )
                    }
                    plucks[string].append(
                        Pluck(
                            at: note.start + Double(order) * Self.apart,
                            depth: Self.depth * note.strength * (order == 0 ? 1 : 0.8),
                            rest: sag,
                            radius: lute.fingertip(at: lute.length - Self.hand, centre: .zero).radius
                        )
                    )
                }
            }
            self.hands = Hands(
                stops: stops,
                plucks: plucks,
                tips: strings.map { _ in lute.fingertip(at: lute.length - Self.hand, centre: .init(up: Self.away)) }
            )
        }
    }
}

extension Performer.Lutenist {
    /// How far from the bridge the strings are plucked: near the rose (chosen).
    public static let hand = Space.Physical.metres(0.10)
    /// How far the fingertip carries a string for the hardest note, from where it meets the string (chosen; to fit).
    public static let depth = Space.Physical.metres(0.0018)
    /// How long after the first string of a course the second slips from the fingertip (chosen).
    public static let apart = Time.Duration.seconds(0.0015)
    /// Where a finger lies to end an open note or mute one, from the nut (chosen).
    public static let lying = Space.Physical.metres(0.12)
    /// How high a lying finger's centre is: it presses the resting string down 1.5 mm (chosen).
    public static let touch = Space.Physical.metres(0.0055)
    /// How long before its note a stopping finger starts to come down (chosen).
    public static let lead = Time.Duration.seconds(0.09)
    /// How long after the last note on a course ends its finger lies on the strings before it leaves (chosen).
    public static let tail = Time.Duration.seconds(1.0)
    /// How high a hand that is away holds its fingers.
    static let away = Space.Physical.metres(0.05)

    /// Sets the player's fingers on the strings as they are at `time`. Call it before each step.
    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        hands.play(&sounding, at: time)
    }
}
