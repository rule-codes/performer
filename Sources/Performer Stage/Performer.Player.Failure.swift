#if Stage
    extension Performer.Player {
        enum Failure: Swift.Error {
            case instrument(Instrument.Error)
            case performer(Performer.Error)
        }
    }
#endif
