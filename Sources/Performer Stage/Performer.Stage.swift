#if Stage
    internal import Acoustics_Room

    extension Performer {
        struct Stage {
            var room: Acoustics.Room
            var depth: Double
            var ahead: Double
            var height: (microphones: Double, sources: Double)
        }
    }

    extension Performer.Stage {
        static let chamber = Self(room: .chamber, depth: 4, ahead: 3, height: (microphones: 1.5, sources: 1.2))
        static let parlour = Self(room: .parlour, depth: 1.5, ahead: 2, height: (microphones: 1.4, sources: 0.8))

        var microphones: [Acoustics.Room.Microphone] {
            Acoustics.Room.Microphone.pair(
                at: Point(x: depth, y: room.size[1] / 2, z: height.microphones),
                facing: Vector(x: 1, y: 0, z: 0),
                spacing: 0.17,
                angle: 110 * Double.pi / 180,
                round: 0.5
            )
        }

        func sounding(_ signals: [[Double]], pan: Double, radiating directivity: Acoustics.Room.Directivity = .omni) throws(Acoustics.Room.Error) -> Acoustics.Room.Sounding {
            try Acoustics.Room.Sounding(
                Acoustics.Room.Source(at: Point(x: depth + ahead, y: room.size[1] / 2 - 2 * pan, z: height.sources), radiating: directivity),
                signals
            )
        }

        func heard(
            _ soundings: [Acoustics.Room.Sounding],
            count: Int,
            interval: Double,
            using generator: inout some RandomNumberGenerator
        ) async throws(Acoustics.Room.Error) -> [[Float]] {
            try await room.heard(soundings, by: microphones, every: interval, using: &generator).map { ear in
                (0..<count).map { $0 < ear.count ? Float(ear[$0]) : 0 }
            }
        }
    }
#endif
