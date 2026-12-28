extension Performer {
    public struct Trumpeter: Sendable, Hashable {
        public let trumpet: Instrument.Trumpet
        public let breaths: [Breath]

        public init(_ notes: [Note], on trumpet: Instrument.Trumpet, tuned tuning: Pitch.Tuning = .standard) {
            let sung = notes.compactMap { note in note.pitch.map { (note: note, pitch: $0) } }.sorted { $0.note.start < $1.note.start }
            self.trumpet = trumpet
            var breaths: [Breath] = []
            breaths.reserveCapacity(sung.count)
            for index in sung.indices {
                breaths.append(
                    Breath(
                        sung[index].note,
                        sounding: Instrument.Trumpet.reached(sung[index].pitch).frequency(in: tuning),
                        before: index + 1 < sung.count ? sung[index + 1].note : nil
                    )
                )
            }
            self.breaths = breaths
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
    ) throws(Performer.Error) -> [Double] {
        let keep = try Performer.keeping(keep)
        let step = interval.underlying
        let steps = try Performer.steps(lasting: duration.underlying, every: step)
        var sound = [Double](repeating: 0, count: steps)
        var tubes: [Frequency.Value<Double>: Acoustics.Tube] = [:]
        for breath in breaths {
            let span = breath.span
            let first = try Performer.counted(span.from / step)
            let last = Swift.min(try Performer.counted((span.to + Self.ring) / step), steps)
            guard first < last else { continue }
            let tube: Acoustics.Tube
            if let made = tubes[breath.frequency] {
                tube = made
            } else {
                do throws(Instrument.Error) {
                    tube = try trumpet.tube(sounding: breath.frequency, every: interval, in: air)
                } catch {
                    throw .instrument(error)
                }
                tubes[breath.frequency] = tube
            }
            var sounding = trumpet.sounding(on: tube, at: breath.frequency, strength: breath.strength)
            for index in first..<last {
                let time = Double(index) * step
                sounding.advance(blown: breath.pressure(of: trumpet, at: time), bent: breath.bent(at: time), using: &generator)
                Performer.add(sounding.heard.underlying, to: &sound, at: index)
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
        var kept: [Double] = []
        kept.reserveCapacity(Performer.kept(of: sound.count, every: keep))
        for centre in sound.indices where centre % keep == 0 {
            var sum = 0.0
            for (tap, weight) in taps.enumerated() {
                let place = centre - half + tap
                if place >= 0, place < sound.count { sum += weight * sound[place] }
            }
            kept.append(sum)
        }
        return kept
    }
}
