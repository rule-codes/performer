internal import Dependency

extension Performer {
    /// A player of the double bass, plucking: each note becomes a finger that stops the string and a fingertip that
    /// draws it and lets it go. A note rings until it is held out or the next note on its string is played; an open
    /// note that the next one takes over needs no finger to end it.
    public struct Bassist: Sendable {
        public let bass: Instrument.Contrabass
        public let hands: Hands

        /// The bassist playing `score` as the rules perform it.
        public init(_ score: some Performer.Score, on bass: Instrument.Contrabass = .init(), rules: Rules = .init()) {
            self.init(rules.perform(score), on: bass)
        }

        /// The bassist playing `notes` as they are.
        public init(_ notes: [Note], on bass: Instrument.Contrabass = .init()) {
            self.bass = bass
            let open = Instrument.Contrabass.open
            let tuning = Dependency.Scope.current[Instrument.Tuning.self]
            var stops = [[Stop]](repeating: [], count: open.count)
            var plucks = [[Pluck]](repeating: [], count: open.count)
            let strung = notes.sorted { $0.start < $1.start }.map { note in
                (
                    note: note,
                    string: note.pitch.map { pitch in open.lastIndex { $0 <= pitch } ?? 0 } ?? open.endIndex - 1
                )
            }
            var ringing = Set<Int>()
            for (index, played) in strung.enumerated() {
                let note = played.note
                let next = strung.dropFirst(index + 1).first { $0.string == played.string }?.note.start
                let raised = note.pitch.map { Double($0.semitones.advanced(by: -(open[played.string]).semitones)) } ?? 0
                let stopped = note.pitch != nil && raised > 0.5
                let place = stopped ? bass.place(raising: raised, on: Cardinal(UInt(played.string))) : Self.lying
                let kind: Stop.Kind = note.pitch == nil ? .muting : stopped ? .pressed : .ending
                let ending = Stop.ending(
                    start: note.start,
                    held: note.held,
                    next: next,
                    frequency: open[played.string].frequency(in: tuning),
                    lead: Self.lead,
                    tail: Self.tail
                )
                let onto = ringing.contains(played.string)
                if ending.lift > .zero { ringing.remove(played.string) } else { ringing.insert(played.string) }
                if kind != .ending || ending.lift > .zero {
                    stops[played.string].append(
                        Stop(
                            kind,
                            arrive: note.start - (onto ? Stop.pace.onto : 0.09),
                            down: onto ? Stop.pace.onto : Stop.pace.down,
                            release: ending.release,
                            leave: ending.leave,
                            lift: ending.lift,
                            tip: bass.fingertip(at: place, centre: .zero),
                            flat: Instrument.Contrabass.flat(at: place, centre: .zero),
                            pressed: Instrument.Contrabass.pressed(at: place),
                            touch: Self.touch,
                            laid: bass.laid(at: place, on: Cardinal(UInt(played.string)))
                        )
                    )
                }
                let sag =
                    stopped
                    ? -Instrument.Contrabass.clearance(at: place).underlying * Self.hand.underlying
                        / (bass.length.underlying - place.underlying)
                    : 0
                plucks[played.string].append(
                    Pluck(
                        at: note.start,
                        depth: Self.depth * note.strength,
                        rest: Space.Physical.metres(sag),
                        radius: bass.fingertip(at: bass.length - Self.hand, centre: .zero).radius
                    )
                )
            }
            self.hands = Hands(
                stops: stops,
                plucks: plucks,
                tips: open.map { _ in bass.fingertip(at: bass.length - Self.hand, centre: .init(up: Self.away)) }
            )
        }
    }
}

extension Performer.Bassist {
    /// How far from the bridge the string is plucked (chosen).
    public static let hand = Space.Physical.metres(0.20)
    /// How far the fingertip carries the string for the hardest note, from where it meets the string (fitted to a
    /// reference line's levels).
    public static let depth = Space.Physical.metres(0.0054)
    /// Where a finger lies to end an open note or mute a thump, from the nut (chosen).
    public static let lying = Space.Physical.metres(0.28)
    /// How high a lying finger's centre is: it presses the resting string down 1.5 mm (chosen).
    public static let touch = Space.Physical.metres(0.0055)
    /// How long before a note the last finger on its string has come off it (chosen).
    public static let lead = Time.Duration.seconds(0.10)
    /// How long after the last note on a string ends its finger lies on the string before it leaves (chosen).
    public static let tail = Time.Duration.seconds(1.4)
    /// How high a hand that is away holds its fingers.
    static let away = Space.Physical.metres(0.05)

    /// Sets the player's fingers on the strings as they are at `time`. Call it before each step.
    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        hands.play(&sounding, at: time)
    }
}
