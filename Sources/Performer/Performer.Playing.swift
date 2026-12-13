internal import Numeric

extension Performer {
    public protocol Playing: Sendable {
        func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>)
    }
}

extension Performer.Lutenist: Performer.Playing {}

extension Performer.Bassist: Performer.Playing {}

extension Performer.Playing {
    public func heard(
        on sounding: Acoustics.String.Bridge,
        lasting duration: Time.Duration.Value<Double>,
        keeping keep: Cardinal = 1,
        settling: Time.Duration.Value<Double>? = nil,
        under quiet: Double = 1e-10,
        from start: Time.Duration.Value<Double> = Time.Duration.seconds(0)
    ) -> [[Double]] {
        var sounding = sounding
        let interval = sounding.body.interval.underlying
        let keep = Swift.max(Int(bitPattern: keep), 1)
        let steps = Swift.max(Int((duration.underlying / interval).rounded()), 0)
        let kept = (steps + keep - 1) / keep
        var ears = [[Double]](repeating: [Double](repeating: 0, count: kept), count: sounding.heard.count)
        let look = Swift.max(Int((0.025 / interval).rounded()), 1)
        let taps = keep > 1 ? Self.lowpass(keeping: keep) : [1]
        let half = taps.count / 2
        var recent = [[Double]](repeating: [Double](repeating: 0, count: taps.count), count: ears.count)
        func keepStep(_ step: Int, _ recent: [[Double]], into ears: inout [[Double]]) {
            let centre = step - half
            guard centre >= 0, centre % keep == 0, centre / keep < kept else { return }
            for ear in ears.indices {
                var sum = 0.0
                for tap in taps.indices { sum += taps[tap] * recent[ear][(step - tap + taps.count * 2) % taps.count] }
                ears[ear][centre / keep] = sum
            }
        }
        var most = 0.0
        var step = 0
        while step < steps + half {
            if step < steps {
                play(&sounding, at: Time.Duration.seconds(start.underlying + Double(step) * interval))
                sounding.advance()
            }
            let heard = step < steps ? sounding.heard : [Double](repeating: 0, count: ears.count)
            for ear in ears.indices { recent[ear][step % taps.count] = heard[ear] }
            keepStep(step, recent, into: &ears)
            step += 1
            if let settling, step < steps, step % look == 0 {
                let energy = sounding.energy.underlying
                most = Swift.max(most, energy)
                if Double(step) * interval > settling.underlying, energy < quiet * most {
                    let kept = (step + keep - 1) / keep
                    return ears.map { Swift.Array($0.prefix(kept)) }
                }
            }
        }
        return ears
    }
}

extension Performer.Playing {
    static func lowpass(keeping keep: Int) -> [Double] {
        let half = 64 * keep
        let cut = 11.0 / 12 / Double(2 * keep)
        var taps = (0...(2 * half)).map { index -> Double in
            let at = Double(index - half)
            let sinc = at == 0 ? 2 * cut : Double.math.sin(2 * Double.pi * cut * at) / (Double.pi * at)
            let turn = 2 * Double.pi * Double(index) / Double(2 * half)
            let window =
                0.35875 - 0.48829 * Double.math.cos(turn) + 0.14128 * Double.math.cos(2 * turn)
                - 0.01168 * Double.math.cos(3 * turn)
            return sinc * window
        }
        let sum = taps.reduce(0, +)
        for index in taps.indices { taps[index] /= sum }
        return taps
    }
}
