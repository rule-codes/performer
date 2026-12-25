#if Stage
    public import Signal

    extension Performer.Program {
        public enum Error: Swift.Error {
            case rate
            case instrument(Instrument.Error)
            case signal(Signal<Float>.Error)
        }
    }

    extension Performer.Program.Error: Swift.Equatable where Effect: Swift.Equatable {}

    extension Performer.Program.Error: Swift.Hashable where Effect: Swift.Hashable {}
#endif
