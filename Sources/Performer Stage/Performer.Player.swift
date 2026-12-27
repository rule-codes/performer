#if Stage
    internal import Acoustics_Room
    internal import Threefry

    extension Performer {
        public enum Player: Hashable, Sendable {
            case lutenist
            case bassist
            case timpanist
            case cellist
            case violinist
            case trumpeter
        }
    }

    extension Performer.Player {
        var cost: Double {
            switch self {
            case .lutenist: 25
            case .cellist: 20
            case .violinist: 8
            case .bassist: 5
            case .timpanist: 3
            case .trumpeter: 3
            }
        }

        func passages(_ notes: [Performer.Note], seconds: Double, on lute: Instrument.Lute? = nil) -> [Performer.Passage] {
            if self == .lutenist, let lute {
                let courses = lute.courses
                return Self.alone(notes, seconds: seconds, courses: courses.count) { Performer.Lutenist.course(of: $0, among: courses) }
            }
            if self == .bassist {
                return Self.alone(notes, seconds: seconds, courses: Instrument.Contrabass.open.count) { Performer.Bassist.course(of: $0) }
            }
            if self == .cellist {
                return Self.bowed(notes, seconds: seconds) { Performer.Cellist($0, on: Instrument.Cello()).touched }
            }
            if self == .violinist {
                return Self.bowed(notes, seconds: seconds) { Performer.Violinist($0, on: Instrument.Violin()).touched }
            }
            if self == .trumpeter { return Performer.Passage.cut(notes, seconds: seconds, alike: true) }
            guard self == .timpanist else { return Performer.Passage.cut(notes, seconds: seconds) }
            var place: [Pitch: Int] = [:]
            var sounding: [[Performer.Note]] = []
            for note in notes {
                guard let pitch = note.pitch else { continue }
                if let drum = place[pitch] {
                    sounding[drum].append(note)
                } else {
                    place[pitch] = sounding.count
                    sounding.append([note])
                }
            }
            return sounding.flatMap { Performer.Passage.cut($0, seconds: seconds) }
        }

        static func alone(_ notes: [Performer.Note], seconds: Double, courses: Int, of course: (Performer.Note) -> Int) -> [Performer.Passage] {
            let byCourse = Dictionary(grouping: notes, by: course)
            return (0..<courses).flatMap { one in
                Performer.Passage.cut(byCourse[one] ?? [], seconds: seconds, alike: true).map { passage in
                    var passage = passage
                    passage.course = one
                    return passage
                }
            }
        }

        static func bowed(
            _ notes: [Performer.Note],
            seconds: Double,
            touched: ([Performer.Note]) -> [[(start: Double, end: Double)]]
        ) -> [Performer.Passage] {
            Performer.Passage.cut(notes, seconds: seconds).flatMap { phrase in
                touched(phrase.notes).enumerated().flatMap { string, spans in
                    var windows: [(start: Double, end: Double)] = []
                    windows.reserveCapacity(spans.count)
                    for span in spans {
                        if let last = windows.last, span.start <= last.end + Performer.Passage.quiet {
                            windows[windows.endIndex - 1].end = Swift.max(last.end, span.end)
                        } else {
                            windows.append(span)
                        }
                    }
                    return windows.compactMap { window -> Performer.Passage? in
                        let from = Swift.max(window.start - Performer.Passage.lead, 0)
                        guard from < phrase.length else { return nil }
                        var passage = phrase
                        passage.course = string
                        passage.from = from
                        passage.start = phrase.start + from
                        passage.settle = window.end - from
                        passage.length = Swift.min(passage.settle + Performer.Passage.ring, phrase.length - from)
                        return passage
                    }
                }
            }
        }

        var round: Bool { self == .bassist || self == .cellist || self == .violinist || self == .trumpeter }

        var directivity: Acoustics.Room.Directivity {
            switch self {
            case .lutenist: .init(toward: Instrument.Lute.listener.map { Vector(x: -$0[2], y: -$0[0], z: 0) })
            case .timpanist: .init(toward: Performer.Timpanist.listener)
            case .bassist, .cellist, .violinist, .trumpeter: .omni
            }
        }

        func heard(_ passage: Performer.Passage, on lute: (lute: Instrument.Lute, body: Instrument.Resonance)?, interval: Double) throws(Instrument.Error) -> [[Double]] {
            var seed = Threefry.Generator(key: Threefry.Key(seed: 7))
            let lasting = Time.Duration.seconds(passage.length)
            let step = Time.Duration.seconds(interval / 2)
            let settling = Time.Duration.seconds(passage.settle)
            switch self {
            case .lutenist:
                guard let (lute, body) = lute else { return [] }
                var sounding = try lute.sounding(on: body, every: step)
                if let course = passage.course { sounding.still = lute.strung.map { $0.course != course } }
                return Performer.Lutenist(passage.notes, on: lute).heard(
                    on: sounding,
                    lasting: lasting,
                    keeping: 2,
                    settling: settling,
                    under: passage.course == nil ? 1e-10 : Performer.Passage.faint
                )

            case .bassist:
                let bass = Instrument.Contrabass()
                var sounding = try bass.sounding(heard: 2, every: step, using: &seed)
                if let course = passage.course { sounding.still = sounding.strings.indices.map { $0 != course } }
                return Performer.Bassist(passage.notes, on: bass).heard(
                    on: sounding,
                    lasting: lasting,
                    keeping: 2,
                    settling: settling,
                    under: passage.course == nil ? 1e-10 : Performer.Passage.faint
                )

            case .timpanist:
                return Performer.Timpanist(passage.notes).heard(lasting: lasting, every: Time.Duration.seconds(interval), using: &seed)

            case .cellist:
                let cello = Instrument.Cello()
                var sounding = cello.sounding(heard: 2, every: step, using: &seed)
                if let course = passage.course { sounding.still = sounding.strings.indices.map { $0 != course } }
                return Performer.Cellist(passage.notes, on: cello).heard(
                    on: sounding,
                    lasting: lasting,
                    keeping: 2,
                    settling: settling,
                    under: passage.course == nil ? 1e-10 : Performer.Passage.faint,
                    from: Time.Duration.seconds(passage.from)
                )

            case .violinist:
                let violin = Instrument.Violin()
                var sounding = violin.sounding(heard: 2, every: step, using: &seed)
                if let course = passage.course { sounding.still = sounding.strings.indices.map { $0 != course } }
                return Performer.Violinist(passage.notes, on: violin).heard(
                    on: sounding,
                    lasting: lasting,
                    keeping: 2,
                    settling: settling,
                    under: passage.course == nil ? 1e-10 : Performer.Passage.faint,
                    from: Time.Duration.seconds(passage.from)
                )

            case .trumpeter:
                return [
                    Performer.Trumpeter(passage.notes, on: Instrument.Trumpet())
                        .heard(lasting: Time.Duration.seconds(passage.settle + 1), every: step, keeping: 2, using: &seed)
                ]
            }
        }
    }
#endif
