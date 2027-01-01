#if Stage
    internal import Byte
    internal import NIST_FIPS_180

    extension Performer {
        struct Take: Sendable {
            let digest: NIST.FIPS.`180`.Digest
            let described: Bool
        }
    }

    extension Performer.Take {
        var seed: UInt64 { digest.bytes.prefix(8).reduce(0) { $0 << 8 | UInt64($1.bitPattern) } }
    }

    extension Performer.Program {
        var takes: [Performer.Take] {
            var met: [NIST.FIPS.`180`.Digest: UInt64] = [:]
            return cues.map { cue in
                let effect = Performer.Shelf.described(cue.effect)
                let cued = NIST.FIPS.`180`.SHA256.digest(Self.bytes([[cue.time.underlying]]) + (effect ?? []))
                let earlier = met[cued, default: 0]
                met[cued] = earlier &+ 1
                let digest = NIST.FIPS.`180`.SHA256.digest(cued.bytes + Self.bytes([[Double(earlier)]]))
                return Performer.Take(digest: digest, described: effect != nil)
            }
        }
    }
#endif
