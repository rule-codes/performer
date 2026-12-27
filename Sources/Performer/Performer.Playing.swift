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
    ) throws(Performer.Error) -> [[Double]] {
        var sounding = sounding
        let interval = sounding.body.interval.underlying
        let keep = try Performer.keeping(keep)
        let steps = try Performer.steps(lasting: duration.underlying, every: interval)
        let kept = Performer.kept(of: steps, every: keep)
        let look = Swift.max(try Performer.counted(0.025 / interval), 1)
        let taps = keep > 1 ? Self.lowpass(keeping: keep) : [1]
        let half = taps.count / 2
        var ears = sounding.heard.map { _ in Performer.Ear(keeping: kept, over: taps.count) }
        var most = 0.0
        var step = 0
        while step < steps + half {
            var heard: [Double] = []
            if step < steps {
                play(&sounding, at: Time.Duration.seconds(start.underlying + Double(step) * interval))
                sounding.advance()
                heard = sounding.heard
            }
            let centre = step - half
            for ear in ears.indices {
                ears[ear].hear(ear < heard.count ? heard[ear] : 0)
                if centre >= 0, centre % keep == 0 { ears[ear].keep(through: taps) }
            }
            step += 1
            if let settling, step < steps, step % look == 0 {
                let energy = sounding.energy.underlying
                most = Swift.max(most, energy)
                if Double(step) * interval > settling.underlying, energy < quiet * most {
                    let kept = Performer.kept(of: step, every: keep)
                    return ears.map { $0.kept(of: kept) }
                }
            }
        }
        return ears.map(\.kept)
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
