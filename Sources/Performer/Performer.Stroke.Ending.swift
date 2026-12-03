extension Performer.Stroke {
    /// How a stroke ends when no note is joined onto it.
    public enum Ending: Hashable, Sendable {
        /// The bow slows to a stop on the string, rests there, and only then lifts: the hair stills the string, and
        /// the note ends.
        case stopped
        /// The bow lifts off while it is still moving, so the string rings on after it.
        case lifted
    }
}
