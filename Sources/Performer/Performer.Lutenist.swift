extension Performer {
    public struct Lutenist: Sendable {
        public let lute: Instrument.Lute
        public let hands: Hands

        public init(
            _ score: some Performer.Score,
            on lute: Instrument.Lute = .init(),
            tuned tuning: Pitch.Tuning = .standard,
            rules: Rules = .init()
        ) {
            self.init(rules.perform(score), on: lute, tuned: tuning)
        }

        public init(_ notes: [Note], on lute: Instrument.Lute = .init(), tuned tuning: Pitch.Tuning = .standard) {
            self.lute = lute
            let courses = lute.courses
            let strings = lute.strung
            var stops = [[Stop]](repeating: [], count: strings.count)
            var plucks = [[Pluck]](repeating: [], count: strings.count)
            let played = notes.sorted { $0.start < $1.start }.map { note in (note: note, course: Self.course(of: note, among: courses)) }
            var ringing = Set<Int>()
            var stringsOfCourse = [[Int]](repeating: [], count: courses.count)
            for string in strings.indices { stringsOfCourse[strings[string].course].append(string) }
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
                for (order, string) in stringsOfCourse[one.course].enumerated() {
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
    package static func course(of note: Performer.Note, among courses: [Pitch]) -> Int {
        note.pitch.map { pitch in courses.lastIndex { $0 <= pitch } ?? 0 } ?? courses.endIndex - 1
    }

    public static let hand = Space.Physical.metres(0.10)
    public static let depth = Space.Physical.metres(0.0018)
    public static let apart = Time.Duration.seconds(0.0015)
    public static let lying = Space.Physical.metres(0.12)
    public static let touch = Space.Physical.metres(0.0055)
    public static let lead = Time.Duration.seconds(0.09)
    public static let tail = Time.Duration.seconds(1.0)
    static let away = Space.Physical.metres(0.05)

    public func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>) {
        hands.play(&sounding, at: time)
    }
}

extension Performer.Lutenist: Swift.Equatable {}
extension Performer.Lutenist: Swift.Hashable {}
