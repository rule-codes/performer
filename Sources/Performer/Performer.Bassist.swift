extension Performer {
    public struct Bassist: Sendable {
        public let bass: Instrument.Contrabass
        public let hands: Hands

        public init(
            _ score: some Performer.Score,
            on bass: Instrument.Contrabass = .init(),
            tuned tuning: Pitch.Tuning = .standard,
            rules: Rules = .init()
        ) throws(Performer.Error) {
            try self.init(rules.perform(score), on: bass, tuned: tuning)
        }

        public init(_ notes: [Note], on bass: Instrument.Contrabass = .init(), tuned tuning: Pitch.Tuning = .standard) throws(Performer.Error) {
            self.bass = bass
            let open = Instrument.Contrabass.open
            var lines = open.map { (open: $0, stops: [Stop](), plucks: [Pluck](), rings: false) }
            let strung = notes.sorted { $0.start < $1.start }.compactMap { note in Lutenist.course(of: note, among: open).map { (note: note, string: $0) } }
            for (index, (note, string)) in strung.enumerated() where 0 <= string && string < lines.count {
                let line = lines[string]
                let course = Cardinal(UInt(bitPattern: string))
                let next = strung.dropFirst(index + 1).first { $0.string == string }?.note.start
                let raised = note.pitch.map { ($0.semitones - line.open.semitones).approximation } ?? 0
                let stopped = note.pitch != nil && raised > 0.5
                let place = stopped ? bass.place(raising: raised, on: course) : Self.lying
                let kind: Stop.Kind = note.pitch == nil ? .muting : stopped ? .pressed : .ending
                let ending = Stop.ending(
                    start: note.start,
                    held: note.held,
                    next: next,
                    frequency: line.open.frequency(in: tuning),
                    lead: Self.lead,
                    tail: Self.tail
                )
                let onto = line.rings
                lines[string].rings = !(ending.lift > .zero)
                if kind != .ending || ending.lift > .zero {
                    lines[string].stops.append(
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
                            laid: bass.laid(at: place, on: course)
                        )
                    )
                }
                let sag =
                    stopped
                    ? -Instrument.Contrabass.clearance(at: place).underlying * Self.hand.underlying
                        / (bass.length.underlying - place.underlying)
                    : 0
                lines[string].plucks.append(
                    try Pluck(
                        at: note.start,
                        depth: Self.depth * note.strength,
                        rest: Space.Physical.metres(sag),
                        radius: bass.fingertip(at: bass.length - Self.hand, centre: .zero).radius
                    )
                )
            }
            self.hands = Hands(
                stops: lines.map(\.stops),
                plucks: lines.map(\.plucks),
                tips: open.map { _ in bass.fingertip(at: bass.length - Self.hand, centre: .init(up: Self.away)) }
            )
        }
    }
}

extension Performer.Bassist {
    package static func course(of note: Performer.Note) -> Int? {
        Performer.Lutenist.course(of: note, among: Instrument.Contrabass.open)
    }

    public static let hand = Space.Physical.metres(0.20)
    public static let depth = Space.Physical.metres(0.0054)
    public static let lying = Space.Physical.metres(0.28)
    public static let touch = Space.Physical.metres(0.0055)
    public static let lead = Time.Duration.seconds(0.10)
    public static let tail = Time.Duration.seconds(1.4)
    static let away = Space.Physical.metres(0.05)

    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        hands.play(&sounding, at: time)
    }
}

extension Performer.Bassist: Swift.Equatable {}
extension Performer.Bassist: Swift.Hashable {}
