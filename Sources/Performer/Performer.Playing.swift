internal import Numeric

extension Performer {
    /// A player of a stringed instrument: what the hands do to the strings at each moment.
    ///
    /// `Lutenist`, `Bassist` and `Fiddler` are players. `heard(on:lasting:keeping:)` steps a whole performance and returns
    /// what each ear heard, so a part of a score is one call.
    public protocol Playing: Sendable {
        /// Sets the player's fingers on the strings as they are at `time`. Called before each step.
        func play(_ sounding: inout Acoustics.String.Bridge, at time: Time.Duration.Value<Double>)
    }
}

extension Performer.Lutenist: Performer.Playing {}

extension Performer.Bassist: Performer.Playing {}

extension Performer.Playing {
    /// The performance on `sounding` from time zero for `duration`, as each of its ears heard it.
    ///
    /// Before each step of `sounding`'s body the player plays at that step's time, then the instrument advances. Of
    /// every `keep` steps one value is kept, low-passed under half the kept rate first, so stepping at 96 kHz and
    /// keeping 2 gives 48 kHz with nothing folded. The result has one channel per ear, each `⌈steps / keep⌉` long, in the body's own unit (pascals
    /// at the distance its directions were heard from).
    ///
    /// With `settling`, the performance ends early once that time has passed and the strings and the body together
    /// hold less than a ten-thousand-millionth of the most energy they held, looked at every fortieth of a second:
    /// what is left is 100 dB under the loudest and is not played on. The channels are then that much shorter.
    public func heard(
        on sounding: Acoustics.String.Bridge,
        lasting duration: Time.Duration.Value<Double>,
        keeping keep: Cardinal = 1,
        settling: Time.Duration.Value<Double>? = nil
    ) -> [[Double]] {
        var sounding = sounding
        let interval = sounding.body.interval.underlying
        let keep = Swift.max(Int(bitPattern: keep), 1)
        let steps = Swift.max(Int((duration.underlying / interval).rounded()), 0)
        let kept = (steps + keep - 1) / keep
        var ears = [[Double]](repeating: [Double](repeating: 0, count: kept), count: sounding.heard.count)
        let look = Swift.max(Int((0.025 / interval).rounded()), 1)
        // WHY: keeping one step of several folds what lies above half the kept rate back under it: a bowed string's
        // partials run on past it. So the steps are low-passed first, and each kept value is that filter at its step.
        let taps = keep > 1 ? Self.lowpass(keeping: keep) : [1]
        let half = taps.count / 2
        var recent = [[Double]](repeating: [Double](repeating: 0, count: taps.count), count: ears.count)
        /// Keeps the low-passed value centred `half` steps before `step`, the newest, if it is one to keep.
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
        // WHY: the low-pass looks `half` steps ahead, so the last values are kept with silence after the performance.
        while step < steps + half {
            if step < steps {
                play(&sounding, at: Time.Duration.seconds(Double(step) * interval))
                sounding.advance()
            }
            let heard = step < steps ? sounding.heard : [Double](repeating: 0, count: ears.count)
            for ear in ears.indices { recent[ear][step % taps.count] = heard[ear] }
            keepStep(step, recent, into: &ears)
            step += 1
            if let settling, step < steps, step % look == 0 {
                let energy = sounding.energy.underlying
                most = Swift.max(most, energy)
                if Double(step) * interval > settling.underlying, energy < 1e-10 * most {
                    let kept = (step + keep - 1) / keep
                    return ears.map { Swift.Array($0.prefix(kept)) }
                }
            }
        }
        return ears
    }
}

extension Performer.Playing {
    /// The low-pass a performance stepped `keep` times as fast as it is kept goes through: a sinc cut at 11/12 of
    /// half the kept rate under a four-term Blackman–Harris window (side lobes 92 dB under), 64 steps a kept value
    /// either side, adding to one.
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
