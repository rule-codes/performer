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

        func passages(_ notes: [Performer.Note], seconds: Double, on lute: Instrument.Lute? = nil) throws(Performer.Error) -> [Performer.Passage] {
            switch self {
            case .lutenist:
                guard let lute else { return Performer.Passage.cut(notes, seconds: seconds) }
                let courses = lute.courses
                return Self.alone(notes, seconds: seconds, courses: courses.count) { Performer.Lutenist.course(of: $0, among: courses) }

            case .bassist:
                return Self.alone(notes, seconds: seconds, courses: Instrument.Contrabass.open.count) { Performer.Bassist.course(of: $0) }

            case .cellist:
                return try Self.bowed(notes, seconds: seconds) { notes throws(Performer.Error) in try Performer.Cellist(notes, on: Instrument.Cello()).touched }

            case .violinist:
                return try Self.bowed(notes, seconds: seconds) { notes throws(Performer.Error) in try Performer.Violinist(notes, on: Instrument.Violin()).touched }

            case .trumpeter: return Performer.Passage.cut(notes, seconds: seconds, alike: true)
            case .timpanist: return Self.drummed(notes, seconds: seconds)
            }
        }

        static func drummed(_ notes: [Performer.Note], seconds: Double) -> [Performer.Passage] {
            var drums: [(pitch: Pitch, notes: [Performer.Note])] = []
            for note in notes {
                guard let pitch = note.pitch else { continue }
                if let drum = drums.firstIndex(where: { $0.pitch == pitch }) {
                    drums[drum].notes.append(note)
                } else {
                    drums.append((pitch, [note]))
                }
            }
            return drums.flatMap { Performer.Passage.cut($0.notes, seconds: seconds) }
        }

        static func alone(_ notes: [Performer.Note], seconds: Double, courses: Int, of course: (Performer.Note) -> Int?) -> [Performer.Passage] {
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
            touched: ([Performer.Note]) throws(Performer.Error) -> [[(start: Double, end: Double)]]
        ) throws(Performer.Error) -> [Performer.Passage] {
            var passages: [Performer.Passage] = []
            for phrase in Performer.Passage.cut(notes, seconds: seconds) {
                for (string, spans) in try touched(phrase.notes).enumerated() {
                    var windows: [(start: Double, end: Double)] = []
                    windows.reserveCapacity(spans.count)
                    for span in spans {
                        if let last = windows.last, span.start <= last.end + Performer.Passage.quiet {
                            _ = windows.popLast()
                            windows.append((last.start, Swift.max(last.end, span.end)))
                        } else {
                            windows.append(span)
                        }
                    }
                    for window in windows {
                        let from = Swift.max(window.start - Performer.Passage.lead, 0)
                        guard from < phrase.length else { continue }
                        var passage = phrase
                        passage.course = string
                        passage.from = from
                        passage.start = phrase.start + from
                        passage.settle = window.end - from
                        passage.length = Swift.min(passage.settle + Performer.Passage.ring, phrase.length - from)
                        passages.append(passage)
                    }
                }
            }
            return passages
        }

        var round: Bool { self == .bassist || self == .cellist || self == .violinist || self == .trumpeter }

        var directivity: Acoustics.Room.Directivity {
            switch self {
            case .lutenist: .init(toward: Instrument.Lute.listener.map { Vector(x: -$0[2], y: -$0[0], z: 0) })
            case .timpanist: .init(toward: Performer.Timpanist.listener)
            case .bassist, .cellist, .violinist, .trumpeter: .omni
            }
        }

        func heard(_ passage: Performer.Passage, on lute: (lute: Instrument.Lute, body: Instrument.Resonance)?, interval: Double) throws(Failure) -> [[Double]] {
            var seed = Threefry.Generator(key: Threefry.Key(seed: 7))
            let step = Time.Duration.seconds(interval / 2)
            switch self {
            case .lutenist:
                guard let lute else { return [] }
                var sounding = try Self.made { () throws(Instrument.Error) in try lute.lute.sounding(on: lute.body, every: step) }
                if let course = passage.course { sounding.still = lute.lute.strung.map { $0.course != course } }
                return try Self.played { () throws(Performer.Error) in try passage.heard(by: Performer.Lutenist(passage.notes, on: lute.lute), on: sounding) }

            case .bassist:
                let sounding = try Self.made { () throws(Instrument.Error) in try Instrument.Contrabass().sounding(heard: 2, every: step, using: &seed) }
                return try Self.played { () throws(Performer.Error) in try passage.heard(by: Performer.Bassist(passage.notes), on: passage.alone(sounding)) }

            case .cellist:
                let sounding = Instrument.Cello().sounding(heard: 2, every: step, using: &seed)
                return try Self.played { () throws(Performer.Error) in try passage.heard(by: Performer.Cellist(passage.notes, on: .init()), on: passage.alone(sounding)) }

            case .violinist:
                let sounding = Instrument.Violin().sounding(heard: 2, every: step, using: &seed)
                return try Self.played { () throws(Performer.Error) in try passage.heard(by: Performer.Violinist(passage.notes, on: .init()), on: passage.alone(sounding)) }

            case .timpanist:
                return try Self.played { () throws(Performer.Error) in
                    try Performer.Timpanist(passage.notes).heard(lasting: Time.Duration.seconds(passage.length), every: Time.Duration.seconds(interval), using: &seed)
                }

            case .trumpeter:
                return try Self.played { () throws(Performer.Error) in
                    try [
                        Performer.Trumpeter(passage.notes, on: Instrument.Trumpet())
                            .heard(lasting: Time.Duration.seconds(passage.settle + 1), every: step, keeping: 2, using: &seed)
                    ]
                }
            }
        }

        func tried(_ note: Performer.Note, on lute: (lute: Instrument.Lute, body: Instrument.Resonance)?, interval: Double) throws(Failure) -> [[Double]] {
            let passages = try Self.played { () throws(Performer.Error) in try passages([note], seconds: 0.03, on: lute?.lute) }
            var ears: [[Double]] = []
            for passage in passages { ears += try heard(passage, on: lute, interval: interval) }
            return ears
        }

        private static func made<Value>(_ body: () throws(Instrument.Error) -> Value) throws(Failure) -> Value {
            do throws(Instrument.Error) {
                return try body()
            } catch {
                throw .instrument(error)
            }
        }

        private static func played<Value>(_ body: () throws(Performer.Error) -> Value) throws(Failure) -> Value {
            do throws(Performer.Error) {
                return try body()
            } catch {
                throw .performer(error)
            }
        }
    }

    extension Performer.Passage {
        func alone(_ sounding: Acoustics.String.Bridge) -> Acoustics.String.Bridge {
            guard let course else { return sounding }
            var sounding = sounding
            sounding.still = sounding.strings.indices.map { $0 != course }
            return sounding
        }

        func heard(by player: some Performer.Playing, on sounding: Acoustics.String.Bridge) throws(Performer.Error) -> [[Double]] {
            try player.heard(
                on: sounding,
                lasting: Time.Duration.seconds(length),
                keeping: 2,
                settling: Time.Duration.seconds(settle),
                under: Self.faint,
                from: Time.Duration.seconds(from)
            )
        }
    }
#endif
