extension Performer {
    public struct Trumpeter: Sendable, Hashable {
        public let trumpet: Instrument.Trumpet
        public let breaths: [Breath]

        public init(_ notes: [Note], on trumpet: Instrument.Trumpet, tuned tuning: Pitch.Tuning = .standard) {
            let sung = notes.filter { $0.pitch != nil }.sorted { $0.start < $1.start }
            self.trumpet = trumpet
            self.breaths = sung.indices.compactMap { index in
                sung[index].pitch.map { pitch in
                    Breath(
                        sung[index],
                        sounding: Instrument.Trumpet.reached(pitch).frequency(in: tuning),
                        before: sung.indices.contains(index + 1) ? sung[index + 1] : nil
                    )
                }
            }
        }
    }
}

extension Performer.Trumpeter {
    static let ring = 0.25

    public func heard(
        lasting duration: Time.Duration.Value<Double>,
        every interval: Time.Duration.Value<Double>,
        keeping keep: Cardinal = 1,
        in air: Acoustics.Air = .room,
        using generator: inout some RandomNumberGenerator
    ) -> [Double] {
        let keep = Swift.max(Int(clamping: keep), 1)
        let step = interval.underlying
        let steps = Swift.max(Int((duration.underlying / step).rounded()), 0)
        var sound = [Double](repeating: 0, count: steps)
        var tubes: [Frequency.Value<Double>: Acoustics.Tube] = [:]
        for breath in breaths {
            let tube = tubes[breath.frequency] ?? trumpet.tube(sounding: breath.frequency, every: interval, in: air)
            tubes[breath.frequency] = tube
            var sounding = trumpet.sounding(on: tube, at: breath.frequency, strength: breath.strength)
            let span = breath.span
            let first = Int((span.lowerBound / step).rounded())
            let last = Swift.min(Int(((span.upperBound + Self.ring) / step).rounded()), steps)
            guard first < last else { continue }
            for index in first..<last {
                let time = Double(index) * step
                sounding.advance(blown: breath.pressure(of: trumpet, at: time), bent: breath.bent(at: time), using: &generator)
                sound[index] += sounding.heard.underlying
            }
        }
        return Self.kept(sound, every: keep)
    }
}

extension Performer.Trumpeter {
    static func kept(_ sound: [Double], every keep: Int) -> [Double] {
        guard keep > 1 else { return sound }
        let taps = Performer.Bassist.lowpass(keeping: keep)
        let half = taps.count / 2
        return stride(from: 0, to: sound.count, by: keep).map { centre in
            let from = Swift.max(half - centre, 0)
            let to = Swift.min(taps.count, sound.count - centre + half)
            var sum = 0.0
            for tap in from..<to { sum += taps[tap] * sound[centre + tap - half] }
            return sum
        }
    }
}
