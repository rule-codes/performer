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
            edition effects: File.Cache.Edition? = nil,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) async throws(Error) -> (music: Signal<Float>, effects: Signal<Float>) {
            try await heard(lasting: length, rate: rate, gain: gain, keeping: store, editions: (players: .target, effects: effects), sound: sound)
        }

        func heard(
            lasting length: Time.Duration.Value<Double>,
            rate: Rate,
            gain: (Effect) -> Signal<Double>.Gain,
            keeping store: File.Cache?,
            editions: (players: File.Cache.Edition?, effects: File.Cache.Edition?),
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) async throws(Error) -> (music: Signal<Float>, effects: Signal<Float>) {
            guard rate.frequency.approximation(as: Double.self) == 48_000 else { throw .rate }
            let count = Swift.max(try Self.counted(length.underlying * 48_000), 0)
            let players = Performer.Shelf(store, edition: editions.players)
            let both = Performer.Shelf(
                store,
                edition: editions.players.flatMap { players in editions.effects.map { players.joined(with: $0) } }
            )
            let music = try await music(seconds: length.underlying, count: count, on: players)
            let effects = try await effects(rate: rate, count: count, gains: cues.map { $0.gain * gain($0.effect) }, on: both, sound: sound)
            do throws(Signal<Float>.Error) {
                return (music: try Signal(rate: rate, channels: music), effects: try Signal(rate: rate, channels: effects))
            } catch {
                throw .signal(error)
            }
        }

        private static var interval: Double { 1.0 / 48_000 }

        private func music(seconds: Double, count: Int, on shelf: Performer.Shelf) async throws(Error) -> [[Float]] {
            let key = Performer.Shelf.described(parts).flatMap { shelf.key("music", Self.bytes([[seconds]]) + $0) }
            if let key, let kept = shelf.channels(for: key, count: count) { return kept }
            let played = try played(count: count, seconds: seconds, interval: Self.interval, shelf: shelf)
            var seed = Threefry.Generator(key: Threefry.Key(seed: 11))
            let music = try await Self.heard(
                zip(parts, played).map { part, ears in
                    (ears.map { $0.map { part.gain.value * $0 } }, part.pan.position, part.player.directivity)
                },
                on: .chamber,
                count: count,
                interval: Self.interval,
                using: &seed
            )
            if let key { shelf.keep(music, for: key) }
            return music
        }

        private func effects(
            rate: Rate,
            count: Int,
            gains: [Signal<Double>.Gain],
            on shelf: Performer.Shelf,
            sound: @escaping @Sendable (Effect, UInt64) -> [Double]
        ) async throws(Error) -> [[Float]] {
            let takes = takes
            let placed = zip(cues, gains).map { cue, gain in [cue.time.underlying, gain.value, cue.pan.position, cue.outside ? 1 : 0] }
            let key =
                takes.allSatisfy(\.described)
                ? shelf.key("effects", Self.bytes([[Double(count)]] + placed) + takes.flatMap(\.digest.bytes)) : nil
            if let key, let kept = shelf.channels(for: key, count: count) { return kept }
            let jobs = zip(cues, takes).map { cue, take in
                (job: Job.effect { [effect = cue.effect, seed = take.seed] in sound(effect, seed) }, cost: 0.0, key: take.described ? shelf.key("effect", take.digest.bytes) : nil)
            }
            let sounds = try sounded(jobs, on: nil, interval: Self.interval, shelf: shelf).map { $0.flatMap { $0 } }
            let silence = [Double](repeating: 0, count: count)
            var indoors: [Int: [Double]] = [:]
            var street = Signal<Float>.Bus(rate: rate, count: Cardinal(UInt(bitPattern: count)))
            for (cue, (gain, sound)) in zip(cues, zip(gains, sounds)) {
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
            var seed = Threefry.Generator(key: Threefry.Key(seed: 12))
            let inside = try await Self.heard(
                indoors.sorted { $0.key < $1.key }.map { spot, channel in ([channel], 0.3 * Double(spot), .omni) },
                on: .parlour,
                count: count,
                interval: Self.interval,
                using: &seed
            )
            let effects: [[Float]]
            do throws(Signal<Float>.Error) {
                let mixed = try Signal(rate: rate, channels: inside).mixed(with: street.signal(), at: 0)
                effects = try (0..<inside.count).map { ear throws(Signal<Float>.Error) in Array(try mixed.channel(Ordinal(UInt(bitPattern: ear)))) }
            } catch {
                throw .signal(error)
            }
            if let key { shelf.keep(effects, for: key) }
            return effects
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
            case effect(@Sendable () -> [Double])
        }

        private func played(count: Int, seconds: Double, interval: Double, shelf: Performer.Shelf) throws(Error) -> [[[Double]]] {
            let lute = try strung(interval: interval)
            let cut = try cut(seconds: seconds, interval: interval, on: lute?.lute, shelf: shelf)
            let sounds = try sounded(cut.jobs, on: lute, interval: interval, shelf: shelf)
            return try mixed(cut.laid, sounds: sounds, count: count)
        }

        private func strung(interval: Double) throws(Error) -> (lute: Instrument.Lute, sounding: Acoustics.String.Bridge)? {
            guard parts.contains(where: { $0.player == .lutenist }) else { return nil }
            let made = Instrument.Lute(ringing: .physical)
            let body: Instrument.Resonance
            do throws(Instrument.Error) {
                body = try made.resonance()
            } catch {
                throw .instrument(error)
            }
            do throws(Performer.Player.Failure) {
                return try Performer.Player.strung(made, on: body, interval: interval)
            } catch {
                throw Self.failed(error)
            }
        }

        private func cut(
            seconds: Double,
            interval: Double,
            on lute: Instrument.Lute?,
            shelf: Performer.Shelf
        ) throws(Error) -> (jobs: [(job: Job, cost: Double, key: File.Cache.Key?)], laid: [(place: Int, passage: Performer.Passage, job: Int)]) {
            var alike: [Swift.String: Int] = [:]
            var jobs: [(job: Job, cost: Double, key: File.Cache.Key?)] = []
            var laid: [(place: Int, passage: Performer.Passage, job: Int)] = []
            do throws(Performer.Error) {
                for (place, part) in parts.enumerated() {
                    for passage in try part.player.passages(part.notes, seconds: seconds, on: lute) {
                        let name = Self.name(passage, played: part.player, interval: interval)
                        if let job = alike[name] {
                            laid.append((place, passage, job))
                        } else {
                            alike[name] = jobs.count
                            laid.append((place, passage, jobs.count))
                            jobs.append((.passage(part.player, passage), passage.length * part.player.cost, shelf.key("passage", [Byte](utf8: name))))
                        }
                    }
                }
            } catch {
                throw .performer(error)
            }
            return (jobs, laid)
        }

        private static func failed(_ failure: Performer.Player.Failure) -> Error {
            switch failure {
            case .instrument(let error): .instrument(error)
            case .performer(let error): .performer(error)
            }
        }

        private func sounded(
            _ jobs: [(job: Job, cost: Double, key: File.Cache.Key?)],
            on lute: (lute: Instrument.Lute, sounding: Acoustics.String.Bridge)?,
            interval: Double,
            shelf: Performer.Shelf
        ) throws(Error) -> [[[Double]]] {
            let queue = jobs.enumerated().sorted { $0.element.cost > $1.element.cost }
            // SAFETY: DispatchQueue.concurrentPerform workers each write one job's sound or failure from their own thread; no await inside.
            let done = Mutex([Result<[[Double]], Performer.Player.Failure>](repeating: .success([]), count: queue.count))
            DispatchQueue.concurrentPerform(iterations: queue.count) { index in
                let (job, _, key) = queue[index].element
                let heard: Result<[[Double]], Performer.Player.Failure>
                if let key, let kept = shelf.bytes(for: key).flatMap(Self.ears) {
                    heard = .success(kept)
                } else {
                    do throws(Performer.Player.Failure) {
                        let ears =
                            switch job {
                            case .passage(let player, let passage): try player.heard(passage, on: lute, interval: interval)
                            case .effect(let sound): [sound()]
                            }
                        if let key { shelf.keep(Self.bytes(ears), for: key) }
                        heard = .success(ears)
                    } catch {
                        heard = .failure(error)
                    }
                }
                done.withLock { $0[index] = heard }
            }

            do throws(Performer.Player.Failure) {
                return try zip(queue, done.withLock { $0 }).sorted { $0.0.offset < $1.0.offset }.map { one throws(Performer.Player.Failure) in try one.1.get() }
            } catch {
                throw Self.failed(error)
            }
        }

        private func mixed(
            _ laid: [(place: Int, passage: Performer.Passage, job: Int)],
            sounds: [[[Double]]],
            count: Int
        ) throws(Error) -> [[[Double]]] {
            let silence = [Double](repeating: 0, count: count)
            var heard = parts.map { _ in [silence, silence] }
            for (place, passage, job) in laid where 0 <= job && job < sounds.count && 0 <= place && place < heard.count {
                do throws(Performer.Error) {
                    try passage.lay(sounds[job], on: &heard[place], hertz: 48_000)
                } catch {
                    throw .performer(error)
                }
            }
            return zip(parts, heard).map { part, ears in
                part.player.round ? [ears.reduce(silence) { sum, ear in zip(sum, ear).map { $0 + $1 } }] : ears
            }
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
            .map { File.Cache($0, limit: .bytes(10_000_000_000)) }
    }
#endif
