#if Stage
    public import Signal

    extension Performer.Program {
        /// Why a program cannot be heard.
        public enum Error: Swift.Error {
            /// The instruments are played at 48 000 ticks a second and at no other rate.
            case rate
            case instrument(Instrument.Error)
            case signal(Signal<Float>.Error)
        }
    }
#endif
