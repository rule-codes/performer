#if Stage
    internal import Acoustics_Room
    public import Byte
    internal import Dispatch
    internal import NIST_FIPS_180
    public import File_Cache
    internal import Synchronization
    public import Rate
    public import Signal
    internal import Threefry

    extension Performer.Program where Effect: Sendable {
        public func heard(
            lasting length: Time.Duration.Value<Double>,
            rate: Rate,
            gain: (Effect) -> Signal<Double>.Gain,
            keeping store: File.Cache? = Performer.passages,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) async throws(Error) -> (music: Signal<Float>, effects: Signal<Float>) {
            guard rate.frequency.approximation(as: Double.self) == 48_000 else { throw .rate }
            let interval = 1.0 / 48_000
            let seconds = length.underlying
            let count = Int((seconds * 48_000).rounded())
            let played = try played(count: count, seconds: seconds, interval: interval, store: store, sound: sound)
            var seed = Threefry.Generator(key: Threefry.Key(seed: 11))

            let music = try await Self.heard(
                zip(parts, played.parts).map { part, ears in
                    (ears.map { $0.map { part.gain.value * $0 } }, part.pan.position, part.player.directivity)
                },
                on: .chamber,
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
            } catch {
                throw .signal(error)
            }
            let inside = try await Self.heard(
                indoors.sorted { $0.key < $1.key }.map { spot, channel in ([channel], 0.3 * Double(spot), .omni) },
                on: .parlour,
                count: count,
                interval: interval,
                using: &seed
            )
            do throws(Signal<Float>.Error) {
                return (
                    music: try Signal(rate: rate, channels: music),
                    effects: try Signal(rate: rate, channels: inside).mixed(with: street.signal(), at: 0)
                )
            } catch {
                throw .signal(error)
            }
        }

        private static func heard(
            _ sounds: [(signals: [[Double]], pan: Double, directivity: Acoustics.Room.Directivity)],
            on stage: Performer.Stage,
            count: Int,
            interval: Double,
            using generator: inout some RandomNumberGenerator
        ) async throws(Error) -> [[Float]] {
            do throws(Acoustics.Room.Error) {
                let soundings = try sounds.map { sound throws(Acoustics.Room.Error) in
                    try stage.sounding(sound.signals, pan: sound.pan, radiating: sound.directivity)
                }
                return try await stage.heard(soundings, count: count, interval: interval, using: &generator)
            } catch {
                throw .room(error)
            }
        }
    }

    extension Performer.Program where Effect: Sendable {
        private enum Job: Sendable {
            case passage(Int, Performer.Passage)
            case effect(Int)
        }

        private func played(
            count: Int,
            seconds: Double,
            interval: Double,
            store: File.Cache?,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) throws(Error) -> (parts: [[[Double]]], effects: [[Double]]) {
            let lute = try strung()
            let cut = cut(seconds: seconds, interval: interval, on: lute?.lute)
            let trials = store == nil ? [:] : try trials(on: lute, interval: interval)
            let sounds = try sounded(cut.jobs, on: lute, interval: interval, store: store, trials: trials, sound: sound)
            return mixed(cut.laid, jobs: cut.jobs, sounds: sounds, count: count)
        }

        private func strung() throws(Error) -> (lute: Instrument.Lute, body: Instrument.Resonance)? {
            guard parts.contains(where: { $0.player == .lutenist }) else { return nil }
            let made = Instrument.Lute(ringing: .physical)
            do throws(Instrument.Error) {
                return (made, try made.resonance())
            } catch {
                throw .instrument(error)
            }
        }

        private func cut(
            seconds: Double,
            interval: Double,
            on lute: Instrument.Lute?
        ) -> (jobs: [Job], laid: [(place: Int, passage: Performer.Passage, job: Int)]) {
            let passages = parts.enumerated().flatMap { place, part in
                part.player.passages(part.notes, seconds: seconds, on: lute).map { (place: place, passage: $0, cost: $0.length * part.player.cost) }
            }
            var alike: [Swift.String: Int] = [:]
            var first: [(place: Int, passage: Performer.Passage, cost: Double)] = []
            var laid: [(place: Int, passage: Performer.Passage, job: Int)] = []
            first.reserveCapacity(passages.count)
            laid.reserveCapacity(passages.count)
            for one in passages.sorted(by: { $0.cost > $1.cost }) {
                let name = Self.name(one.passage, played: parts[one.place].player, interval: interval)
                if let job = alike[name] {
                    laid.append((one.place, one.passage, job))
                } else {
                    alike[name] = first.count
                    laid.append((one.place, one.passage, first.count))
                    first.append(one)
                }
            }
            return (first.map { Job.passage($0.place, $0.passage) } + cues.indices.map { Job.effect($0) }, laid)
        }

        private func trials(
            on lute: (lute: Instrument.Lute, body: Instrument.Resonance)?,
            interval: Double
        ) throws(Error) -> [Performer.Player: [Byte]] {
            var trials: [Performer.Player: [Byte]] = [:]
            for part in parts where trials[part.player] == nil {
                guard let first = part.notes.first(where: { $0.pitch != nil }) else { continue }
                var note = first
                note.start = Time.Duration.seconds(0.005)
                note.held = Time.Duration.seconds(0.02)
                var trial = Performer.Passage(start: 0, length: 0.03, settle: 0.03, notes: [note])
                if part.player == .lutenist, let lute { trial.course = Performer.Lutenist.course(of: note, among: lute.lute.courses) }
                if part.player == .bassist { trial.course = Performer.Bassist.course(of: note) }
                if part.player == .cellist { trial.course = Performer.Cellist.strung([note]).first?.string }
                if part.player == .violinist { trial.course = Performer.Violinist.strung([note]).first?.string }
                do throws(Instrument.Error) {
                    trials[part.player] = Self.bytes(try part.player.heard(trial, on: lute, interval: interval))
                } catch {
                    throw .instrument(error)
                }
            }
            return trials
        }

        private func sounded(
            _ jobs: [Job],
            on lute: (lute: Instrument.Lute, body: Instrument.Resonance)?,
            interval: Double,
            store: File.Cache?,
            trials: [Performer.Player: [Byte]],
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) throws(Error) -> [Int: [[Double]]] {
            // SAFETY: DispatchQueue.concurrentPerform workers each write one job's sound or failure from their own thread; no await inside.
            let done = Mutex<[Int: Result<[[Double]], Instrument.Error>]>([:])
            DispatchQueue.concurrentPerform(iterations: jobs.count) { [parts, cues, lute, trials] index in
                let heard: Result<[[Double]], Instrument.Error>
                switch jobs[index] {
                case .passage(let place, let passage):
                    let player = parts[place].player
                    var key: File.Cache.Key?
                    if store != nil, let trial = trials[player] {
                        var hasher = NIST.FIPS.`180`.SHA256.Hasher()
                        hasher.update([Byte](utf8: Self.name(passage, played: player, interval: interval)))
                        hasher.update(trial)
                        key = File.Cache.Key(digest: hasher.finalize())
                    }
                    if let store, let key, let kept = store.bytes(for: key).flatMap(Self.ears) {
                        heard = .success(kept)
                    } else {
                        do throws(Instrument.Error) {
                            let ears = try player.heard(passage, on: lute, interval: interval)
                            if let store, let key {
                                do throws(File.Cache.Error) {
                                    try store.keep(Self.bytes(ears), for: key)
                                } catch {}
                            }
                            heard = .success(ears)
                        } catch {
                            heard = .failure(error)
                        }
                    }

                case .effect(let place): heard = .success([sound(cues[place].effect, UInt64(place))])
                }
                done.withLock { $0[index] = heard }
            }

            let results = done.withLock { $0 }
            var sounds: [Int: [[Double]]] = [:]
            for index in jobs.indices {
                guard let result = results[index] else { continue }
                do throws(Instrument.Error) {
                    sounds[index] = try result.get()
                } catch {
                    throw .instrument(error)
                }
            }

            return sounds
        }

        private func mixed(
            _ laid: [(place: Int, passage: Performer.Passage, job: Int)],
            jobs: [Job],
            sounds: [Int: [[Double]]],
            count: Int
        ) -> (parts: [[[Double]]], effects: [[Double]]) {
            var heard = [[[Double]]](repeating: [[Double]](repeating: [Double](repeating: 0, count: count), count: 2), count: parts.count)
            var effects = [[Double]](repeating: [], count: cues.count)
            for one in laid {
                guard let ears = sounds[one.job] else { continue }
                one.passage.lay(ears, on: &heard[one.place], hertz: 48_000)
            }
            for (index, job) in jobs.enumerated() {
                guard case .effect(let place) = job, let ears = sounds[index] else { continue }
                effects[place] = ears[0]
            }
            for (place, part) in parts.enumerated() where part.player.round {
                heard[place] = [zip(heard[place][0], heard[place][1]).map { $0 + $1 }]
            }
            return (heard, effects)
        }
    }

    extension Performer.Program {
        static func name(_ passage: Performer.Passage, played player: Performer.Player, interval: Double) -> Swift.String {
            "\(player) \(interval) \(passage.course.map { "course \($0) under \(Performer.Passage.faint) " } ?? "")\(passage.from == 0 ? "" : "from \(passage.from) ")\(passage.length) \(passage.settle) \(passage.notes)"
        }

        static func bytes(_ ears: [[Double]]) -> [Byte] {
            var bytes: [Byte] = []
            bytes.reserveCapacity(8 + ears.reduce(0) { $0 + 8 + 8 * $1.count })
            func add(_ value: UInt64) {
                for shift in (0..<8) { bytes.append(Byte(bitPattern: UInt8(truncatingIfNeeded: value >> UInt64(8 * shift)))) }
            }
            add(UInt64(ears.count))
            for ear in ears {
                add(UInt64(ear.count))
                for value in ear { add(value.bitPattern) }
            }
            return bytes
        }

        static func ears(_ bytes: [Byte]) -> [[Double]]? {
            var reader = Instrument.Resonance.Reader(bytes: bytes)
            guard let count = reader.number(), count <= 16 else { return nil }
            var ears: [[Double]] = []
            for _ in 0..<count {
                guard let ear = reader.doubles() else { return nil }
                ears.append(ear)
            }
            return reader.offset == bytes.count ? ears : nil
        }
    }

    extension Performer {
        public static let passages: File.Cache? = File.Cache.directory("Performer/Passages")
            .map { File.Cache($0, limit: .bytes(2_000_000_000)) }
    }
#endif
