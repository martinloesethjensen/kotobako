import Foundation

/// Which courses of the picker have been opened once, so the rest can say "New". On-device only.
public struct OpenedCourses {
    public static let defaultsKey = "courses.opened"

    private let defaults: UserDefaults
    private var ids: Set<String>

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        self.ids = Set(defaults.stringArray(forKey: Self.defaultsKey) ?? [])
    }

    public func isNew(_ id: String) -> Bool {
        !ids.contains(id)
    }

    public mutating func markOpened(_ id: String) {
        guard ids.insert(id).inserted else { return }
        defaults.set(ids.sorted(), forKey: Self.defaultsKey)
    }
}
