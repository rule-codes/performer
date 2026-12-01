#if Stage
    internal import Acoustics_Room

    extension Performer {
        /// A room with a pair of microphones `depth` metres from its near wall, facing what sounds `ahead` metres on.
        struct Stage {
            var room: Acoustics.Room
            var depth: Double
            var ahead: Double
            /// How high the pair hangs, and how high what sounds is.
            var height: (microphones: Double, sources: Double)
        }
    }

    extension Performer.Stage {
        /// Where the players sit.
        static let chamber = Self(room: .chamber, depth: 4, ahead: 3, height: (microphones: 1.5, sources: 1.2))
        /// Where the indoor effects sound.
        static let parlour = Self(room: .parlour, depth: 1.5, ahead: 2, height: (microphones: 1.4, sources: 0.8))

        /// Two cardioids 17 cm apart, 110° between them.
        var microphones: [Acoustics.Room.Microphone] {
            Acoustics.Room.Microphone.pair(
                at: Point(x: depth, y: room.size[1] / 2, z: height.microphones),
                facing: Vector(x: 1, y: 0, z: 0),
                spacing: 0.17,
                angle: 110 * Double.pi / 180,
                round: 0.5
            )
        }

        /// `signals` sounding 2 m × `pan` to the side (right is −y).
        func sounding(_ signals: [[Double]], pan: Double, radiating directivity: Acoustics.Room.Directivity = .omni) -> Acoustics.Room.Sounding {
            Acoustics.Room.Sounding(
                Acoustics.Room.Source(at: Point(x: depth + ahead, y: room.size[1] / 2 - 2 * pan, z: height.sources), radiating: directivity),
                signals
            )
        }

        /// What the pair hears, as many values as `count`.
        func heard(
            _ soundings: [Acoustics.Room.Sounding],
            count: Int,
            interval: Double,
            using generator: inout some RandomNumberGenerator
        ) -> [[Float]] {
            room.heard(soundings, by: microphones, every: interval, using: &generator).map { ear in
                (0..<count).map { $0 < ear.count ? Float(ear[$0]) : 0 }
            }
        }
    }
#endif
