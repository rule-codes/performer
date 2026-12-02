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
    /// every `keep` steps the first is kept, so stepping at 96 kHz and keeping 2 gives 48 kHz, as the reference
    /// renders do. The result has one channel per ear, each `⌈steps / keep⌉` long, in the body's own unit (pascals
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
        var most = 0.0
        var step = 0
        while step < steps {
            play(&sounding, at: Time.Duration.seconds(Double(step) * interval))
            sounding.advance()
            if step % keep == 0 {
                let heard = sounding.heard
                for ear in ears.indices { ears[ear][step / keep] = heard[ear] }
            }
            step += 1
            if let settling, step % look == 0 {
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
