#if Stage
    internal import Acoustics_Room
    internal import Dispatch
    internal import Lock
    public import Rate
    public import Signal
    internal import Threefry

    extension Performer.Program where Effect: Sendable {
        /// The program heard for `length`: the players in the chamber, the indoor effects in the parlour, what is
        /// outside as it is.
        ///
        /// `sound` gives an effect dry, in pascals at a metre, one value each tick of `rate`, seeded by its place in
        /// the program, and `gain` what it is scaled by beside its cue's own gain. Every passage and effect is computed
        /// on a core of its own. The parlour is 4 m wide, so an effect stands at the nearest of five places across
        /// 2.4 m.
        public func heard(
            lasting length: Time.Duration.Value<Double>,
            rate: Rate,
            gain: (Effect) -> Signal<Double>.Gain,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) throws(Error) -> (music: Signal<Float>, effects: Signal<Float>) {
            guard rate.frequency.approximation(as: Double.self) == 48_000 else { throw .rate }
            let interval = 1.0 / 48_000
            let seconds = length.underlying
            let count = Int((seconds * 48_000).rounded())
            let played = try played(count: count, seconds: seconds, interval: interval, sound: sound)
            var seed = Threefry.Generator(key: Threefry.Key(seed: 11))

            let music = Performer.Stage.chamber.heard(
                zip(parts, played.parts).map { part, ears in
                    Performer.Stage.chamber.sounding(
                        ears.map { $0.map { part.gain.value * $0 } },
                        pan: part.pan.position,
                        radiating: part.player.directivity
                    )
                },
                count: count,
                interval: interval,
                using: &seed
            )

            var indoors: [Int: [Double]] = [:]
            var street = Signal<Float>.Bus(rate: rate, count: Cardinal(UInt(count)))
            do throws(Signal<Float>.Error) {
                for (cue, sound) in zip(cues, played.effects) {
                    let gain = cue.gain * gain(cue.effect)
                    if cue.outside {
                        let signal = try Signal(rate: rate, channels: [sound.map { Float($0) }])
                        let instant: Rational
                        do throws(Rational.Error) {
                            instant = try Rational(exactly: cue.time.underlying)
                        } catch {
                            preconditionFailure("an effect's time is a finite number of seconds")
                        }
                        street.lay(signal, at: instant, gain: Signal<Float>.Gain(gain), pan: Signal<Float>.Pan(cue.pan))
                        continue
                    }
                    let spot = Swift.min(Swift.max(Int((cue.pan.position / 0.3).rounded()), -2), 2)
                    var channel = indoors.removeValue(forKey: spot) ?? [Double](repeating: 0, count: count)
                    let from = Int((cue.time.underlying * 48_000).rounded())
                    for (index, value) in sound.enumerated() where from + index >= 0 && from + index < channel.count {
                        channel[from + index] += gain.value * value
                    }
                    indoors[spot] = channel
                }
                let inside = Performer.Stage.parlour.heard(
                    indoors.sorted { $0.key < $1.key }.map { spot, channel in
                        Performer.Stage.parlour.sounding([channel], pan: 0.3 * Double(spot))
                    },
                    count: count,
                    interval: interval,
                    using: &seed
                )
                return (
                    music: try Signal(rate: rate, channels: music),
                    effects: try Signal(rate: rate, channels: inside).mixed(with: street.signal(), at: 0)
                )
            } catch {
                throw .signal(error)
            }
        }
    }

    extension Performer.Program where Effect: Sendable {
        private enum Job: Sendable {
            case passage(Int, Performer.Passage)
            case effect(Int)
        }

        /// Every part and effect played dry, the longest first so the last to finish is short.
        private func played(
            count: Int,
            seconds: Double,
            interval: Double,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) throws(Error) -> (parts: [[[Double]]], effects: [[Double]]) {
            var lute: (lute: Instrument.Lute, body: Instrument.Resonance)?
            if parts.contains(where: { $0.player == .lutenist }) {
                let made = Instrument.Lute(ringing: .physical)
                do throws(Instrument.Error) {
                    lute = (made, try made.resonance())
                } catch {
                    throw .instrument(error)
                }
            }

            let passages = parts.enumerated().flatMap { place, part in
                part.player.passages(part.notes, seconds: seconds).map { (place: place, passage: $0, cost: $0.length * part.player.cost) }
            }
            let jobs = passages.sorted { $0.cost > $1.cost }.map { Job.passage($0.place, $0.passage) } + cues.indices.map { Job.effect($0) }

            // WHY: a lock: a film's sound is asked for synchronously, so no actor can own what the parallel jobs leave here.
            let done = Lock<[Int: [[Double]]]>([:])
            DispatchQueue.concurrentPerform(iterations: jobs.count) { [parts, cues, lute] index in
                let heard =
                    switch jobs[index] {
                    case .passage(let place, let passage): parts[place].player.heard(passage, on: lute, interval: interval)
                    case .effect(let place): [sound(cues[place].effect, UInt64(place))]
                    }
                done.withLock { $0[index] = heard }
            }

            var heard = [[[Double]]](repeating: [[Double]](repeating: [Double](repeating: 0, count: count), count: 2), count: parts.count)
            var effects = [[Double]](repeating: [], count: cues.count)
            for (index, job) in jobs.enumerated() {
                guard let ears = done.withLock({ $0[index] }) else { continue }
                switch job {
                case .passage(let place, let passage): passage.lay(ears, on: &heard[place], hertz: 48_000)
                case .effect(let place): effects[place] = ears.first ?? []
                }
            }
            for (place, part) in parts.enumerated() where part.player.round {
                heard[place] = [zip(heard[place][0], heard[place][1]).map { $0 + $1 }]
            }
            return (heard, effects)
        }
    }
#endif
