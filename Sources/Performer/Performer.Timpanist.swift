internal import Numeric

extension Performer {
    public struct Timpanist: Sendable {
        public let drums: [Instrument.Kettledrum]
        public let strokes: [[(time: Time.Duration.Value<Double>, speed: Velocity.Value<Double>)]]

        public init(_ notes: [Note], in air: Acoustics.Air = .room) {
            var pitches: [Pitch] = []
            var strokes: [[(time: Time.Duration.Value<Double>, speed: Velocity.Value<Double>)]] = []
            for note in notes.sorted(by: { $0.start < $1.start }) {
                guard let pitch = note.pitch else { continue }
                let drum = pitches.firstIndex(of: pitch) ?? pitches.count
                if drum == pitches.count {
                    pitches.append(pitch)
                    strokes.append([])
                }
                strokes[drum].append((note.start, Self.speed(note.strength)))
            }
            self.drums = pitches.map { pitch in
                Instrument.Kettledrum(sounding: pitch.frequency(in: .standard), radius: Self.radius(for: pitch), in: air)
            }
            self.strokes = strokes
        }
    }
}

extension Performer.Timpanist {
    public static let set: [(diameter: Space::Space.Length<Space.Physical, Double>, range: ClosedRange<Pitch>)] = [
        (Space.Physical.metres(32 * 0.0254), Pitch(.d, octave: 2)...Pitch(.a, octave: 2)),
        (Space.Physical.metres(29 * 0.0254), Pitch(.f, octave: 2)...Pitch(.c, octave: 3)),
        (Space.Physical.metres(26 * 0.0254), Pitch(.a.sharp, octave: 2)...Pitch(.f, octave: 3)),
        (Space.Physical.metres(23 * 0.0254), Pitch(.d, octave: 3)...Pitch(.a, octave: 3)),
    ]

    public static func radius(for pitch: Pitch) -> Space::Space.Length<Space.Physical, Double> {
        func distance(_ range: ClosedRange<Pitch>) -> Int {
            Swift.abs(2 * pitch.semitones - range.lowerBound.semitones - range.upperBound.semitones)
        }
        var best = set[0]
        for drum in set.dropFirst() where distance(drum.range) < distance(best.range) { best = drum }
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
    ) -> [[Double]] {
        let keep = Swift.max(Int(bitPattern: keep), 1)
        let step = interval.underlying
        let steps = Swift.max(Int((duration.underlying / step).rounded()), 0)
        let kept = (steps + keep - 1) / keep
        var ears = [[Double]](repeating: [Double](repeating: 0, count: kept), count: directions.count)
        for (drum, kettledrum) in drums.enumerated() {
            var resonator = kettledrum.resonator(heard: directions, below: top, every: interval, in: air, using: &generator)
            let starts = strokes[drum].map { Int(($0.time.underlying / step).rounded()) }
            let first = starts.first ?? steps
            var next = 0
            var index = first
            while index < steps {
                while next < starts.count, starts[next] <= index {
                    resonator.strike(with: Instrument.Kettledrum.felt, at: strokes[drum][next].speed)
                    next += 1
                }
                resonator.advance()
                if index % keep == 0 {
                    for ear in ears.indices { ears[ear][index / keep] += resonator.heard[ear] }
                }
                index += 1
            }
        }
        return ears
    }
}
