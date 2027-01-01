#if Stage
    internal import Byte
    internal import File_Cache
    internal import Fingerprint

    extension Performer {
        struct Shelf: Sendable {
            let kept: (store: File.Cache, edition: File.Cache.Edition)?

            init(_ store: File.Cache?, edition: File.Cache.Edition?) {
                kept = store.flatMap { store in edition.map { (store, $0) } }
            }
        }
    }

    extension Performer.Shelf {
        static func described(_ subject: some Any) -> [Byte]? {
            Fingerprint.bytes(of: subject).map { $0.map(Byte.init(bitPattern:)) }
        }

        func key(_ kind: Swift.String, _ bytes: [Byte]) -> File.Cache.Key? {
            kept.map { File.Cache.Key($0.edition, of: [Byte](utf8: "performer \(kind)\n") + bytes) }
        }

        func bytes(for key: File.Cache.Key) -> [Byte]? { kept?.store.bytes(for: key) }

        func keep(_ bytes: [Byte], for key: File.Cache.Key) {
            do throws(File.Cache.Error) {
                try kept?.store.keep(bytes, for: key)
            } catch {}
        }
    }

    extension Performer.Shelf {
        func keep(_ channels: [[Float]], for key: File.Cache.Key) { keep(Self.bytes(channels), for: key) }

        func channels(for key: File.Cache.Key, count: Int) -> [[Float]]? {
            bytes(for: key).flatMap { Self.channels($0, count: count) }
        }

        static func bytes(_ channels: [[Float]]) -> [Byte] {
            var bytes: [Byte] = []
            bytes.reserveCapacity(channels.reduce(0) { $0 &+ 4 &* $1.count })
            for channel in channels {
                for value in channel {
                    for shift in 0..<4 { bytes.append(Byte(bitPattern: UInt8(truncatingIfNeeded: value.bitPattern >> UInt32(8 * shift)))) }
                }
            }
            return bytes
        }

        static func floats(_ bytes: [Byte]) -> [Float] {
            var floats: [Float] = []
            floats.reserveCapacity(bytes.count / 4)
            var (word, shift): (UInt32, UInt32) = (0, 0)
            for byte in bytes {
                word |= UInt32(byte.bitPattern) << shift
                shift = (shift &+ 8) & 31
                guard shift == 0 else { continue }
                floats.append(Float(bitPattern: word))
                word = 0
            }
            return floats
        }

        static func channels(_ bytes: [Byte], count: Int) -> [[Float]]? {
            guard count >= 0, bytes.count / 8 == count, bytes.count.isMultiple(of: 8) else { return nil }
            let values = floats(bytes)
            return [Array(values.prefix(count)), Array(values.suffix(count))]
        }
    }
#endif
