internal import Numeric

extension Performer {
    /// The KTH rules for musical performance, each at its published size: they turn a sheet as written into notes
    /// as played. Each rule's quantity k is 1 at its default size, and 0 turns it off.
    ///
    /// The rules act on each note's inter-onset interval (its DR, the time to the next onset; the last note's is its
    /// length) and on its level in decibels, which becomes the pluck's strength as an amplitude. Then the shared
    /// drift moves every onset.
    public struct Rules: Hashable, Sendable {
        /// Phrase arch: K. Friberg (1995), "Matching the rule parameters of PHRASE ARCH to performances of
        /// 'Träumerei'", STL-QPSR 36(2–3): 63–70, eqs. 1–7, p. 65; Director Musices' default palette sets K = 1.5.
        public var phrase: Double = 1.5
        /// Where in each phrase the arch turns from quickening to slowing, as a share of the phrase: 0.3, as in
        /// Friberg (1995), Fig. 1.
        public var turn: Double = 0.3
        /// High loud: +0.25 dB a semitone above C4 (3 dB an octave) at k = 1, as Director Musices 2.5 computes it
        /// (Friberg 1991, Computer Music Journal 15(2), where the rule is defined, was not opened).
        public var high: Double = 1
        /// Duration contrast: short notes shorter and softer, up to 16.5 ms and 0.825 dB at a 200 ms note, at k = 1,
        /// as Director Musices 2.5 computes it (its published table, Friberg 1991, was not opened).
        public var contrast: Double = 1
        /// Final ritardando: the notes in the last 1.3 k seconds slow as a runner stops, tempo
        /// v(x) = [1 + (w^q − 1) x]^(1/q) with q = 3 and the final tempo w = 1 / (1 + 3k), a quarter at k = 1
        /// (Friberg and Sundberg 1999, J. Acoust. Soc. Am. 105: 1469–1484, as Director Musices 2.5 implements it;
        /// the paper itself was not opened).
        public var ritard: Double = 1

        public init(
            phrase: Double = 1.5,
            turn: Double = 0.3,
            high: Double = 1,
            contrast: Double = 1,
            ritard: Double = 1
        ) {
            self.phrase = phrase
            self.turn = turn
            self.high = high
            self.contrast = contrast
            self.ritard = ritard
        }
    }
}

extension Performer.Rules {
    /// No rule at all: the sheet as written.
    public static let none = Self(phrase: 0, high: 0, contrast: 0, ritard: 0)

    /// Duration contrast's base, in ms, at an interval of `interval` ms: 0 at 30 ms, −11 at 200, −7 at 400 and 0 at
    /// 600, straight between, and 0 outside.
    static func contrasted(_ interval: Double) -> Double {
        let points: [(Double, Double)] = [(30, 0), (200, -11), (400, -7), (600, 0)]
        guard interval > 30, interval < 600 else { return 0 }
        for (a, b) in zip(points, points.dropFirst()) where interval <= b.0 {
            return a.1 + (b.1 - a.1) * (interval - a.0) / (b.0 - a.0)
        }
        return 0
    }

    /// The phrase arch's change to a note's interval, as a share, and to its level in dB, at `position` (0 at the
    /// phrase's first onset, 1 at its last), Friberg (1995) eqs. 1–2 and 5–6 with Acc 1, Power 2 and Amp 1. The
    /// last note's interval is changed as the others, its level not at all (eq. 3 with Last 1, and p. 65).
    func arch(at position: Double, last: Bool) -> (interval: Double, level: Double) {
        let k = phrase
        if position < turn {
            let x = position / turn
            return (0.1 * k * (1 - x) * (1 - x), -0.5 * k * (1 - x) * (1 - x))
        }
        let x = turn < 1 ? (position - turn) / (1 - turn) : 1
        return (0.2 * k * x * x, last ? 0 : -0.1 * k * x * x)
    }

    /// The sheet performed: its notes in order of onset, each moved, lengthened or shortened, and played harder or
    /// softer by the rules, then moved by `drift`.
    ///
    /// Each note's interval is kept as written, in seconds, with its level change in dB, and its onset as played so
    /// far. The final ritardando's `reached(x)` is the time to reach `x` of the span at tempo v, ∫₀ˣ ds / v(s),
    /// scaled by its nominal length.
    public func perform(_ sheet: Performer.Sheet, drift: Performer.Drift = .shared) -> [Performer.Note] {
        let order = sheet.notes.indices.sorted { sheet.notes[$0].start < sheet.notes[$1].start }
        guard !order.isEmpty else { return [] }
        let notes = order.map { sheet.notes[$0] }
        let count = notes.count
        var place = [Int](repeating: 0, count: sheet.notes.count)
        for (sorted, written) in order.enumerated() { place[written] = sorted }
        var interval = (0..<count).map { index in
            index + 1 < count ? (notes[index + 1].start - notes[index].start).underlying : notes[index].held.underlying
        }
        var level = [Double](repeating: 0, count: count)
        for phrase in sheet.phrases {
            let members = phrase.map { place[$0] }.sorted()
            guard let first = members.first, let last = members.last, last > first else { continue }
            let span = (notes[last].start - notes[first].start).underlying
            for index in members {
                let position = span > 0 ? (notes[index].start - notes[first].start).underlying / span : 0
                let change = arch(at: position, last: index == last)
                interval[index] *= 1 + change.interval
                level[index] += change.level
            }
        }
        notes.indices.forEach { index in
            guard let pitch = notes[index].pitch else { return }
            level[index] += high * Double(pitch.semitones + 12 - 60) / 4
            if index + 1 < count {
                let base = Self.contrasted(interval[index] * 1_000)
                interval[index] += 1.5 * contrast * base / 1_000
                level[index] += 0.075 * contrast * base
            }
        }
        var onset = [notes[0].start.underlying]
        notes.indices.dropFirst().forEach { index in onset.append(onset[index - 1] + interval[index - 1]) }
        if ritard > 0, count > 1 {
            let end = onset[count - 1]
            let from = Swift.max(end - 1.3 * ritard, onset[0])
            let length = end - from
            let w = 1 / (1 + 3 * ritard)
            let q = 3.0
            let a = Double.math.pow(w, q) - 1
            func reached(_ x: Double) -> Double {
                length * (Double.math.pow(1 + a * x, 1 - 1 / q) - 1) / (a * (1 - 1 / q))
            }
            if length > 0 {
                onset.indices.forEach { index in
                    guard onset[index] > from else { return }
                    onset[index] = from + reached((onset[index] - from) / length)
                }
                let before = onset[count - 1] - onset[count - 2]
                interval[count - 1] = Swift.max(interval[count - 1], 1.25 * before)
            }
        }
        return (0..<count).map { index in
            var note = notes[index]
            let played = index + 1 < count ? onset[index + 1] - onset[index] : interval[index]
            let written =
                index + 1 < count ? (notes[index + 1].start - notes[index].start).underlying : note.held.underlying
            let start = onset[index]
            note.start = Time.Duration.seconds(start + drift.deviation(at: Time.Duration.seconds(start)).underlying)
            note.held = Time.Duration.seconds(note.held.underlying * (written > 0 ? played / written : 1))
            note.strength *= Double.math.pow(10, level[index] / 20)
            return note
        }
    }

    /// `score` performed.
    public func perform(_ score: some Performer.Score, drift: Performer.Drift = .shared) -> [Performer.Note] {
        perform(score.sheet, drift: drift)
    }
}
