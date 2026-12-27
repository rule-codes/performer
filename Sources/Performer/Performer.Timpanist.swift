internal import Numeric

extension Performer {
    public struct Timpanist: Sendable {
        public let drums: [Instrument.Kettledrum]
        public let strokes: [[(time: Time.Duration.Value<Double>, speed: Velocity.Value<Double>)]]

        public init(_ notes: [Note], in air: Acoustics.Air = .room) {
            var struck: [(pitch: Pitch, strokes: [(time: Time.Duration.Value<Double>, speed: Velocity.Value<Double>)])] = []
            for note in notes.sorted(by: { $0.start < $1.start }) {
                guard let pitch = note.pitch else { continue }
                let stroke = (time: note.start, speed: Self.speed(note.strength))
                if let drum = struck.firstIndex(where: { $0.pitch == pitch }) {
                    struck[drum].strokes.append(stroke)
                } else {
                    struck.append((pitch, [stroke]))
                }
            }
            self.drums = struck.map { drum in
                Instrument.Kettledrum(sounding: drum.pitch.frequency(in: .standard), radius: Self.radius(for: drum.pitch), in: air)
            }
            self.strokes = struck.map(\.strokes)
        }
    }
}

extension Performer.Timpanist {
    public static let set: [(diameter: Space::Space.Length<Space.Physical, Double>, lowest: Pitch, highest: Pitch)] = [
        (Space.Physical.metres(32 * 0.0254), Pitch(.d, octave: 2), Pitch(.a, octave: 2)),
        (Space.Physical.metres(29 * 0.0254), Pitch(.f, octave: 2), Pitch(.c, octave: 3)),
        (Space.Physical.metres(26 * 0.0254), Pitch(.a.sharp, octave: 2), Pitch(.f, octave: 3)),
        (Space.Physical.metres(23 * 0.0254), Pitch(.d, octave: 3), Pitch(.a, octave: 3)),
    ]

    public static func radius(for pitch: Pitch) -> Space::Space.Length<Space.Physical, Double> {
        func distance(_ lowest: Pitch, _ highest: Pitch) -> Integer {
            (2 * pitch.semitones - lowest.semitones - highest.semitones).absolute
        }
        var best = set[0]
        for drum in set.dropFirst() where distance(drum.lowest, drum.highest) < distance(best.lowest, best.highest) { best = drum }
        return Space.Physical.metres(best.diameter.underlying / 2)
    }

    public static func speed(_ strength: Double) -> Velocity.Value<Double> {
        let strength = Swift.min(Swift.max(strength, 0), 1)
        return Velocity.amount(0.5 * Double.math.pow(10, strength))
    }

    public static var listener: [Vector<3, Double>] {
        let up = Double.math.sin(Double.pi / 6)
        let out = Double.math.cos(Double.pi / 6)
        let side = Double.math.sin(Double.pi / 9)
        let ahead = Double.math.cos(Double.pi / 9)
        return [Vector(x: -out * ahead, y: -out * side, z: up), Vector(x: -out * ahead, y: out * side, z: up)]
    }
}

extension Performer.Timpanist {
    public func heard(
        toward directions: [Vector<3, Double>] = Self.listener,
        lasting duration: Time.Duration.Value<Double>,
        every interval: Time.Duration.Value<Double>,
        keeping keep: Cardinal = 1,
        below top: Frequency.Value<Double> = Frequency.hertz(6_500),
        in air: Acoustics.Air = .room,
        using generator: inout some RandomNumberGenerator
    ) throws(Performer.Error) -> [[Double]] {
        let keep = try Performer.keeping(keep)
        let step = interval.underlying
        let steps = try Performer.steps(lasting: duration.underlying, every: step)
        let kept = Performer.kept(of: steps, every: keep)
        var ears = [[Double]](repeating: [Double](repeating: 0, count: kept), count: directions.count)
        for (kettledrum, struck) in zip(drums, strokes) {
            var resonator = kettledrum.resonator(heard: directions, below: top, every: interval, in: air, using: &generator)
            var coming: [(start: Int, speed: Velocity.Value<Double>)] = []
            coming.reserveCapacity(struck.count)
            for stroke in struck { coming.append((try Performer.counted(stroke.time.underlying / step), stroke.speed)) }
            var index = coming.reduce(steps) { Swift.min($0, $1.start) }
            var next = 0
            while index < steps {
                while next < coming.count, coming[next].start <= index {
                    resonator.strike(with: Instrument.Kettledrum.felt, at: coming[next].speed)
                    next += 1
                }
                resonator.advance()
                if index % keep == 0 {
                    let heard = resonator.heard
                    for ear in ears.indices where ear < heard.count { Performer.add(heard[ear], to: &ears[ear], at: index / keep) }
                }
                index += 1
            }
        }
        return ears
    }
}
