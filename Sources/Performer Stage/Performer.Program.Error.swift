#if Stage
    public import Acoustics_Room
    public import Signal

    extension Performer.Program {
        public enum Error: Swift.Error {
            case rate
            case instrument(Instrument.Error)
            case performer(Performer.Error)
            case room(Acoustics.Room.Error)
            case signal(Signal<Float>.Error)
        }
    }

    extension Performer.Program.Error: Swift.Equatable where Effect: Swift.Equatable {}

    extension Performer.Program.Error: Swift.Hashable where Effect: Swift.Hashable {}
#endif
