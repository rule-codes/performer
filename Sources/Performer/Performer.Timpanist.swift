internal import Numeric

extension Performer {
    /// A timpanist: each pitch is played on its own kettledrum, tuned to it, of the size whose usual range sits
    /// best around it, struck by the felt at a speed set by how hard the note is played.
    ///
    /// A struck drum rings until it dies away: the hand that muffles a head is not played, so a note's `held` is
    /// not used. A note with no pitch is not played.
    public struct Timpanist: Sendable {
        /// The drums, one for each pitch played, in the order the pitches are first played.
        public let drums: [Instrument.Kettledrum]
        /// The strokes on each drum, in time order: when, and how fast the felt meets the head.
        public let strokes: [[(time: Time.Duration.Value<Double>, speed: Velocity.Value<Double>)]]

        /// The timpanist playing `notes` as they are.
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
    /// The usual set of four drums: each head's diameter, and the range it is usually tuned in, lowest first.
    ///
    /// The 32, 29, 26 and 23 inch drums of an orchestra's set, D2–A2, F2–C3, B♭2–F3 and D3–A3 (Adler,
    /// *The Study of Orchestration*, 3rd ed., 2002, ch. 13, the timpani's usual ranges).
    public static let set: [(diameter: Space::Space.Length<Space.Physical, Double>, range: ClosedRange<Pitch>)] = [
        (Space.Physical.metres(32 * 0.0254), Pitch(.d, octave: 2)...Pitch(.a, octave: 2)),
        (Space.Physical.metres(29 * 0.0254), Pitch(.f, octave: 2)...Pitch(.c, octave: 3)),
        (Space.Physical.metres(26 * 0.0254), Pitch(.a.sharp, octave: 2)...Pitch(.f, octave: 3)),
        (Space.Physical.metres(23 * 0.0254), Pitch(.d, octave: 3)...Pitch(.a, octave: 3)),
    ]

    /// The head's radius for `pitch`: the drum of the set whose range's middle is nearest the pitch, so a pitch in
    /// two ranges goes where its head is neither slack nor strained; a tie goes to the larger drum.
    public static func radius(for pitch: Pitch) -> Space::Space.Length<Space.Physical, Double> {
        func distance(_ range: ClosedRange<Pitch>) -> Int {
            Swift.abs(2 * pitch.semitones - range.lowerBound.semitones - range.upperBound.semitones)
        }
        var best = set[0]
        for drum in set.dropFirst() where distance(drum.range) < distance(best.range) { best = drum }
        return Space.Physical.metres(best.diameter.underlying / 2)
    }

    /// The felt's speed for a note played `strength` hard, from 0 to 1: 0.5 to 5 m/s, evenly in decibels, so the
    /// whole range of strength spans 20 dB of stroke. The ends are the soft and hard strokes swift-instrument's
    /// kettledrum tests hold (0.7 and 5 m/s); the even spread in decibels is chosen.
    public static func speed(_ strength: Double) -> Velocity.Value<Double> {
        let strength = Swift.min(Swift.max(strength, 0), 1)
        return Velocity.amount(0.5 * Double.math.pow(10, strength))
    }

    /// Two directions in front of the drums, 30° above the heads and 20° to either side of the line facing the
    /// player, the heads lying in z = 0 and struck along x: as a listener in front of the set hears them.
    public static var listener: [Vector<3, Double>] {
        let up = Double.math.sin(Double.pi / 6)
        let out = Double.math.cos(Double.pi / 6)
        let side = Double.math.sin(Double.pi / 9)
        let ahead = Double.math.cos(Double.pi / 9)
        return [Vector(x: -out * ahead, y: -out * side, z: up), Vector(x: -out * ahead, y: out * side, z: up)]
    }
}

extension Performer.Timpanist {
    /// The drums played from time zero for `duration`, as heard toward each of `directions`.
    ///
    /// Each drum's modes below `top` are drawn once with `generator`, in the order of `drums`, and stepped every
    /// `interval`; at each stroke's step the felt is thrown at the head. Of every `keep` steps the first is kept.
    /// The result has one channel per direction, the drums' sound summed, in pascals at the distance the drums'
    /// radiation is given for.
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
