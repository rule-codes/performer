#if Stage
    public import Signal

    extension Performer.Program {
        public enum Error: Swift.Error {
            case rate
            case instrument(Instrument.Error)
            case signal(Signal<Float>.Error)
        }
    }
#endif
