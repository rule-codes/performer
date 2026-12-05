import Performer
import Testing

extension `Performer Tests` {
    /// The reference renders: one double bass note (its body drawn with seed 7) and the first three seconds of a
    /// held lute phrase on its computed body, at 96 kHz sampled to 48 kHz. They run in an optimized build only, as
    /// their simulations are slow in a debug build.
    @Suite(.enabled(if: optimized)) struct Reference {}

    #if DEBUG
        static let optimized = false
    #else
        static let optimized = true
    #endif
}

extension `Performer Tests`.Reference {
    static let interval = 1 / 96_000.0

    /// One double bass note: key 36, strength 0.79, from 0.1 s for 0.6 s, one second in all, every other sample.
    static func bass(_ bass: Instrument.Contrabass) -> [Float] {
        var generator = `Performer Tests`.Seeded(state: 7)
        var sounding = bass.sounding(heard: 6, every: Time.Duration.seconds(Self.interval), using: &generator)
        let player = Performer.Bassist(
            [.init(at: 0.1, pitch: Pitch(semitones: 24), strength: 0.79, held: 0.6)],
            on: bass
        )
        let total = Int(1.0 / Self.interval)
        var out = [Float](repeating: 0, count: total / 2 + 1)
        (0..<total).forEach { step in
            player.play(&sounding, at: Time.Duration.seconds(Double(step) * Self.interval))
            sounding.advance()
            if step % 2 == 0 { out[step / 2] = Float(sounding.heard.reduce(0, +)) }
        }
        return out
    }

    /// The default lute's body, computed once.
    static let resonance: Instrument.Resonance = {
        do throws(Instrument.Error) {
            return try Instrument.Lute().resonance()
        } catch {
            fatalError("the default lute's body: \(error)")
        }
    }()

    /// The first three seconds of the lute's held phrase, in stereo, every other sample, heard toward
    /// `Instrument.Lute.listener`.
    static func lute(_ lute: Instrument.Lute, on resonance: Instrument.Resonance) -> [Float] {
        let played: [(at: Double, key: Double)] = [
            (0.221, 55), (0.700, 57), (1.031, 58), (1.231, 60), (1.381, 62), (1.501, 63),
            (1.641, 65), (1.761, 67), (1.916, 69), (2.061, 70), (2.321, 53), (2.411, 60),
        ]
        let notes: [Performer.Note] = played.indices.map { index in
            let start = played[index].at
            let next = index + 1 < played.count ? played[index + 1].at : start + 1.5
            return .init(
                at: Time.Duration.seconds(start),
                pitch: Pitch(semitones: Int(played[index].key) - 12),
                strength: 0.55,
                held: Time.Duration.seconds(max(next - start, 0.3) + 0.6)
            )
        }
        var sounding = lute.sounding(on: resonance, every: Time.Duration.seconds(Self.interval))
        let player = Performer.Lutenist(notes, on: lute)
        let total = Int(3.0 / Self.interval)
        var out = [Float](repeating: 0, count: (total / 2 + 1) * 2)
        (0..<total).forEach { step in
            player.play(&sounding, at: Time.Duration.seconds(Double(step) * Self.interval))
            sounding.advance()
            if step % 2 == 0 {
                out[step / 2 * 2] = Float(sounding.heard[0])
                out[step / 2 * 2 + 1] = Float(sounding.heard[1])
            }
        }
        return out
    }

    /// The two renders with the strings' physical losses in place of the fitted ring times.
    @Test func `With physical losses both references render, finite and sounding`() {
        let bass = Self.bass(Instrument.Contrabass(ringing: .physical))
        let lute = Self.lute(Instrument.Lute(ringing: .physical), on: Self.resonance)
        for samples in [bass, lute] {
            #expect(samples.allSatisfy { $0.isFinite })
            #expect(samples.contains { $0 != 0 })
        }
    }

    /// The bass note's hand leaves 1.4 s after the note ends. Its finger, lying on the string, took its weight off as it
    /// lifted and let the open string ring again about 20 dB under the note: an echo. Now nothing after the hand leaves
    /// is more than 3 dB over the note's tail just before, measured on the change from sample to sample as `The note
    /// starts at its time` measures it.
    @Test(arguments: [Instrument.Contrabass(), Instrument.Contrabass(ringing: .physical)])
    func `After the last note the hand leaves without a sound`(bass: Instrument.Contrabass) {
        var generator = `Performer Tests`.Seeded(state: 7)
        var sounding = bass.sounding(heard: 6, every: Time.Duration.seconds(Self.interval), using: &generator)
        let player = Performer.Bassist(
            [.init(at: 0.1, pitch: Pitch(semitones: 24), strength: 0.79, held: 0.6)],
            on: bass
        )
        let leave = player.hands.stops.flatMap { $0 }.map(\.leave).max() ?? .zero
        let window = Int(0.05 / Self.interval)
        var previous = 0.0
        var changes: [Double] = []
        (0..<Int(2.8 / Self.interval)).forEach { step in
            player.play(&sounding, at: Time.Duration.seconds(Double(step) * Self.interval))
            sounding.advance()
            let heard = sounding.heard.reduce(0, +)
            changes.append((heard - previous) * (heard - previous))
            previous = heard
        }
        func level(_ from: Int) -> Double { changes[from..<(from + window)].reduce(0, +) / Double(window) }
        let left = Int(leave.underlying / Self.interval)
        let tail = level(left - window)
        let after = stride(from: left, to: changes.count - window, by: window / 2).map(level).max() ?? 0
        #expect(leave > 2)
        #expect(tail > 0)
        #expect(after <= 2 * tail)
    }
}
