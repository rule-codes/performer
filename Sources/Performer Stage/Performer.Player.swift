#if Stage
    internal import Acoustics_Room
    internal import Threefry

    extension Performer {
        /// Who plays a part.
        public enum Player: Hashable, Sendable {
            case lutenist
            case bassist
            case timpanist
            case cellist
            case violinist
        }
    }

    extension Performer.Player {
        /// How long a second of the player's part takes to compute, against the others'.
        var cost: Double {
            switch self {
            case .lutenist: 25
            case .cellist: 20
            case .violinist: 8
            case .bassist: 5
            case .timpanist: 3
            }
        }

        /// The passages the part is played in; each kettledrum is one of its own.
        func passages(_ notes: [Performer.Note], seconds: Double) -> [Performer.Passage] {
            guard self == .timpanist else { return Performer.Passage.cut(notes, seconds: seconds) }
            let pitches = notes.reduce(into: [Pitch]()) { found, note in
                if let pitch = note.pitch, !found.contains(pitch) { found.append(pitch) }
            }
            return pitches.flatMap { pitch in Performer.Passage.cut(notes.filter { $0.pitch == pitch }, seconds: seconds) }
        }

        /// Whether the player's two ears are random draws, not directions, so they are summed and sound alike all round.
        var round: Bool { self == .bassist || self == .cellist || self == .violinist }

        /// The directions the player's ears hear, turned into the room: the lute's board faces the microphones, its
        /// strings across the stage.
        var directivity: Acoustics.Room.Directivity {
            switch self {
            case .lutenist: .init(toward: Instrument.Lute.listener.map { Vector(x: -$0[2], y: -$0[0], z: 0) })
            case .timpanist: .init(toward: Performer.Timpanist.listener)
            case .bassist, .cellist, .violinist: .omni
            }
        }

        /// What the player's two ears hear of `passage`, in pascals at a metre, one value each `interval` seconds, the
        /// strings stepped at half of it, ended early once its last note is let go and it is as good as silent. Each
        /// passage draws from the same seed.
        func heard(_ passage: Performer.Passage, on lute: (lute: Instrument.Lute, body: Instrument.Resonance)?, interval: Double) -> [[Double]] {
            var seed = Threefry.Generator(key: Threefry.Key(seed: 7))
            let lasting = Time.Duration.seconds(passage.length)
            let step = Time.Duration.seconds(interval / 2)
            let settling = Time.Duration.seconds(passage.settle)
            switch self {
            case .lutenist:
                guard let (lute, body) = lute else { return [] }
                return Performer.Lutenist(passage.notes, on: lute).heard(on: lute.sounding(on: body, every: step), lasting: lasting, keeping: 2, settling: settling)

            case .bassist:
                let bass = Instrument.Contrabass()
                return Performer.Bassist(passage.notes, on: bass).heard(on: bass.sounding(heard: 2, every: step, using: &seed), lasting: lasting, keeping: 2, settling: settling)

            case .timpanist:
                return Performer.Timpanist(passage.notes).heard(lasting: lasting, every: Time.Duration.seconds(interval), using: &seed)

            case .cellist:
                let cello = Instrument.Cello()
                return Performer.Cellist(passage.notes, on: cello).heard(on: cello.sounding(heard: 2, every: step, using: &seed), lasting: lasting, keeping: 2, settling: settling)

            case .violinist:
                let violin = Instrument.Violin()
                return Performer.Violinist(passage.notes, on: violin).heard(on: violin.sounding(heard: 2, every: step, using: &seed), lasting: lasting, keeping: 2, settling: settling)
            }
        }
    }
#endif
