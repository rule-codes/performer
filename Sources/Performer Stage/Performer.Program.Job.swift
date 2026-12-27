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
            let count = Swift.max(try Self.counted(seconds * 48_000), 0)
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

            let silence = [Double](repeating: 0, count: count)
            var indoors: [Int: [Double]] = [:]
            var street = Signal<Float>.Bus(rate: rate, count: Cardinal(UInt(bitPattern: count)))
            for (cue, sound) in zip(cues, played.effects) {
                let gain = cue.gain * gain(cue.effect)
                if cue.outside {
                    let signal: Signal<Float>
                    do throws(Signal<Float>.Error) {
                        signal = try Signal(rate: rate, channels: [sound.map { Float($0) }])
                    } catch {
                        throw .signal(error)
                    }
                    let instant: Rational
                    do throws(Rational.Error) {
                        instant = try Rational(exactly: cue.time.underlying)
                    } catch {
                        throw .performer(.uncountable)
                    }
                    street.lay(signal, at: instant, gain: Signal<Float>.Gain(gain), pan: Signal<Float>.Pan(cue.pan))
                    continue
                }
                let spot = Swift.min(Swift.max(try Self.counted(cue.pan.position / 0.3), -2), 2)
                var channel = indoors.removeValue(forKey: spot) ?? silence
                let from = try Self.counted(cue.time.underlying * 48_000)
                Performer.Passage.add(sound.map { gain.value * $0 }, to: &channel, at: from)
                indoors[spot] = channel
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

        private static func counted(_ value: Double) throws(Error) -> Int {
            do throws(Performer.Error) {
                return try Performer.counted(value)
            } catch {
                throw .performer(error)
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
            case passage(Performer.Player, Performer.Passage)
            case effect(Effect, UInt64)
        }

        private func played(
            count: Int,
            seconds: Double,
            interval: Double,
            store: File.Cache?,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) throws(Error) -> (parts: [[[Double]]], effects: [[Double]]) {
            let lute = try strung()
            let trials = store == nil ? [:] : try trials(on: lute, interval: interval)
            let cut = try cut(seconds: seconds, interval: interval, on: lute?.lute)
            let sounds = try sounded(cut.jobs, on: lute, interval: interval, store: store, trials: trials, sound: sound)
            return try mixed(cut.laid, sounds: sounds, count: count)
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
        ) throws(Error) -> (jobs: [Job], laid: [(place: Int, passage: Performer.Passage, job: Int)]) {
            var passages: [(place: Int, passage: Performer.Passage, player: Performer.Player, cost: Double, name: Swift.String)] = []
            do throws(Performer.Error) {
                for (place, part) in parts.enumerated() {
                    for passage in try part.player.passages(part.notes, seconds: seconds, on: lute) {
                        passages.append((place, passage, part.player, passage.length * part.player.cost, Self.name(passage, played: part.player, interval: interval)))
                    }
                }
            } catch {
                throw .performer(error)
            }
            var alike: [Swift.String: Int] = [:]
            var first: [Job] = []
            var laid: [(place: Int, passage: Performer.Passage, job: Int)] = []
            first.reserveCapacity(passages.count)
            laid.reserveCapacity(passages.count)
            for one in passages.sorted(by: { $0.cost > $1.cost }) {
                if let job = alike[one.name] {
                    laid.append((one.place, one.passage, job))
                } else {
                    alike[one.name] = first.count
                    laid.append((one.place, one.passage, first.count))
                    first.append(.passage(one.player, one.passage))
                }
            }
            return (first + cues.enumerated().map { Job.effect($1.effect, UInt64(truncatingIfNeeded: $0)) }, laid)
        }

        private static func failed(_ failure: Performer.Player.Failure) -> Error {
            switch failure {
            case .instrument(let error): .instrument(error)
            case .performer(let error): .performer(error)
            }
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
                do throws(Performer.Player.Failure) {
                    trials[part.player] = Self.bytes(try part.player.heard(trial, on: lute, interval: interval))
                } catch {
                    throw Self.failed(error)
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
        ) throws(Error) -> [[[Double]]] {
            // SAFETY: DispatchQueue.concurrentPerform workers each write one job's sound or failure from their own thread; no await inside.
            let done = Mutex([Result<[[Double]], Performer.Player.Failure>](repeating: .success([]), count: jobs.count))
            DispatchQueue.concurrentPerform(iterations: jobs.count) { index in
                let heard: Result<[[Double]], Performer.Player.Failure>
                switch jobs[index] {
                case .passage(let player, let passage):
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
                        do throws(Performer.Player.Failure) {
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

                case .effect(let effect, let seed): heard = .success([sound(effect, seed)])
                }
                done.withLock { $0[index] = heard }
            }

            do throws(Performer.Player.Failure) {
                return try done.withLock { $0 }.map { result throws(Performer.Player.Failure) in try result.get() }
            } catch {
                throw Self.failed(error)
            }
        }

        private func mixed(
            _ laid: [(place: Int, passage: Performer.Passage, job: Int)],
            sounds: [[[Double]]],
            count: Int
        ) throws(Error) -> (parts: [[[Double]]], effects: [[Double]]) {
            let silence = [Double](repeating: 0, count: count)
            var heard = parts.map { _ in [silence, silence] }
            for (place, passage, job) in laid where 0 <= job && job < sounds.count && 0 <= place && place < heard.count {
                do throws(Performer.Error) {
                    try passage.lay(sounds[job], on: &heard[place], hertz: 48_000)
                } catch {
                    throw .performer(error)
                }
            }
            return (
                zip(parts, heard).map { part, ears in
                    part.player.round ? [ears.reduce(silence) { sum, ear in zip(sum, ear).map { $0 + $1 } }] : ears
                },
                sounds.suffix(cues.count).map { $0.flatMap { $0 } }
            )
        }
    }

    extension Performer.Program {
        static func name(_ passage: Performer.Passage, played player: Performer.Player, interval: Double) -> Swift.String {
            "\(player) \(interval) \(passage.course.map { "course \($0) under \(Performer.Passage.faint) " } ?? "")\(passage.from == 0 ? "" : "from \(passage.from) ")\(passage.length) \(passage.settle) \(passage.notes)"
        }

        static func bytes(_ ears: [[Double]]) -> [Byte] {
            var bytes: [Byte] = []
            bytes.reserveCapacity(ears.reduce(8) { $0 &+ 8 &+ 8 &* $1.count })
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
