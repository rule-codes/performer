internal import Numeric
internal import Product_Macro

extension Performer {
    @Memberwise
    public struct Rules: Hashable, Sendable {
        public var phrase: Double = 1.5
        public var turn: Double = 0.3
        public var high: Double = 1
        public var contrast: Double = 1
        public var ritard: Double = 1
    }
}

extension Performer.Rules {
    public static let none = Self(phrase: 0, high: 0, contrast: 0, ritard: 0)

    static func contrasted(_ interval: Double) -> Double {
        let points: [(Double, Double)] = [(30, 0), (200, -11), (400, -7), (600, 0)]
        var level = 0.0
        for (a, b) in zip(points, points.dropFirst()) where interval > a.0 && interval <= b.0 {
            level = a.1 + (b.1 - a.1) * (interval - a.0) / (b.0 - a.0)
        }
        return level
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

    public func perform(_ sheet: Performer.Sheet, drift: Performer.Drift = .none) -> [Performer.Note] {
        let order = sheet.notes.enumerated().sorted { $0.element.start < $1.element.start }
        var line = order.map { (note: $0.element, interval: $0.element.held.underlying, level: 0.0, onset: 0.0) }
        guard let opening = line.first?.note.start.underlying else { return [] }
        var place = [Int](repeating: 0, count: line.count)
        for (index, one) in order.enumerated() { place[one.offset] = index }
        for index in line.indices where index + 1 < line.count {
            line[index].interval = (line[index + 1].note.start - line[index].note.start).underlying
        }
        for phrase in sheet.phrases { shape(&line, place[phrase.clamped(to: place.indices)].sorted()) }
        for index in line.indices {
            guard let pitch = line[index].note.pitch else { continue }
            line[index].level += high * (pitch.semitones + 12 - 60).approximation / 4
            if index + 1 < line.count {
                let base = Self.contrasted(line[index].interval * 1_000)
                line[index].interval += 1.5 * contrast * base / 1_000
                line[index].level += 0.075 * contrast * base
            }
        }
        var onset = opening
        for index in line.indices {
            line[index].onset = onset
            onset += line[index].interval
        }
        slow(&line, from: opening)
        var notes: [Performer.Note] = []
        notes.reserveCapacity(line.count)
        for index in line.indices {
            let current = line[index]
            var note = current.note
            let start = current.onset
            let next = index + 1 < line.count ? line[index + 1] : nil
            let played = next.map { $0.onset - start } ?? current.interval
            let written = (next.map { $0.note.start - note.start } ?? note.held).underlying
            note.start = Time.Duration.seconds(start + drift.deviation(at: Time.Duration.seconds(start)).underlying)
            note.held = Time.Duration.seconds(note.held.underlying * (written > 0 ? played / written : 1))
            note.strength *= Double.math.pow(10, current.level / 20)
            notes.append(note)
        }
        return notes
    }

    private typealias Line = [(note: Performer.Note, interval: Double, level: Double, onset: Double)]

    private func shape(_ line: inout Line, _ members: [Int]) {
        guard let first = members.first, let last = members.last, first >= 0, last > first, last < line.count else { return }
        let begins = line[first].note.start
        let span = (line[last].note.start - begins).underlying
        for index in members where 0 <= index && index < line.count {
            let position = span > 0 ? (line[index].note.start - begins).underlying / span : 0
            let change = arch(at: position, last: index == last)
            line[index].interval *= 1 + change.interval
            line[index].level += change.level
        }
    }

    private func slow(_ line: inout Line, from opening: Double) {
        let last = line.count - 1
        guard ritard > 0, last >= 1 else { return }
        let end = line[last].onset
        let from = Swift.max(end - 1.3 * ritard, opening)
        let length = end - from
        let w = 1 / (1 + 3 * ritard)
        let q = 3.0
        let a = Double.math.pow(w, q) - 1
        func reached(_ x: Double) -> Double {
            length * (Double.math.pow(1 + a * x, 1 - 1 / q) - 1) / (a * (1 - 1 / q))
        }
        guard length > 0 else { return }
        for index in line.indices where line[index].onset > from {
            line[index].onset = from + reached((line[index].onset - from) / length)
        }
        let before = line[last].onset - line[last - 1].onset
        line[last].interval = Swift.max(line[last].interval, 1.25 * before)
    }

    public func perform(_ score: some Performer.Score, drift: Performer.Drift = .none) -> [Performer.Note] {
        perform(score.sheet, drift: drift)
    }
}
