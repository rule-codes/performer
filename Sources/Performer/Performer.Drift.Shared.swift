public import Dependency

extension Performer.Drift {
    public enum Shared: Dependency.Key {}
}

extension Performer.Drift.Shared {
    public static var liveValue: Performer.Drift { .none }
}
