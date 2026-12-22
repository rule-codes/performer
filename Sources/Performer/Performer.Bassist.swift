extension Performer {
    public struct Bassist: Sendable {
        public let bass: Instrument.Contrabass
        public let hands: Hands

        public init(
            _ score: some Performer.Score,
            on bass: Instrument.Contrabass = .init(),
            tuned tuning: Pitch.Tuning = .standard,
            rules: Rules = .init()
        ) {
            self.init(rules.perform(score), on: bass, tuned: tuning)
        }

        public init(_ notes: [Note], on bass: Instrument.Contrabass = .init(), tuned tuning: Pitch.Tuning = .standard) {
            self.bass = bass
            let open = Instrument.Contrabass.open
            var stops = [[Stop]](repeating: [], count: open.count)
            var plucks = [[Pluck]](repeating: [], count: open.count)
            let strung = notes.sorted { $0.start < $1.start }.map { note in (note: note, string: Self.course(of: note)) }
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
    package static func course(of note: Performer.Note) -> Int {
        let open = Instrument.Contrabass.open
        return note.pitch.map { pitch in open.lastIndex { $0 <= pitch } ?? 0 } ?? open.endIndex - 1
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
