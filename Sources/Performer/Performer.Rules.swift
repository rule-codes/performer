internal import Numeric

extension Performer {
    public struct Rules: Hashable, Sendable {
        public var phrase: Double = 1.5
        public var turn: Double = 0.3
        public var high: Double = 1
        public var contrast: Double = 1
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
    public static let none = Self(phrase: 0, high: 0, contrast: 0, ritard: 0)

    static func contrasted(_ interval: Double) -> Double {
        let points: [(Double, Double)] = [(30, 0), (200, -11), (400, -7), (600, 0)]
        guard interval > 30, interval < 600 else { return 0 }
        for (a, b) in zip(points, points.dropFirst()) where interval <= b.0 {
            return a.1 + (b.1 - a.1) * (interval - a.0) / (b.0 - a.0)
        }
        return 0
    }

    func arch(at position: Double, last: Bool) -> (interval: Double, level: Double) {
        let k = phrase
        if position < turn {
            let x = position / turn
            return (0.1 * k * (1 - x) * (1 - x), -0.5 * k * (1 - x) * (1 - x))
        }
        let x = turn < 1 ? (position - turn) / (1 - turn) : 1
        return (0.2 * k * x * x, last ? 0 : -0.1 * k * x * x)
    }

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
        for index in notes.indices {
            guard let pitch = notes[index].pitch else { continue }
            level[index] += high * Double(pitch.semitones + 12 - 60) / 4
            if index + 1 < count {
                let base = Self.contrasted(interval[index] * 1_000)
                interval[index] += 1.5 * contrast * base / 1_000
                level[index] += 0.075 * contrast * base
            }
        }
        var onset = [notes[0].start.underlying]
        for index in notes.indices.dropFirst() { onset.append(onset[index - 1] + interval[index - 1]) }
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
                for index in onset.indices {
                    guard onset[index] > from else { continue }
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

    public func perform(_ score: some Performer.Score, drift: Performer.Drift = .shared) -> [Performer.Note] {
        perform(score.sheet, drift: drift)
    }
}
