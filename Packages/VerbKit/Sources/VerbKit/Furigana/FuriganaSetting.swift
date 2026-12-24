import Foundation

/// The "Show furigana" setting, a Bool in the App Group defaults (on when absent).
public enum FuriganaSetting {
    public static let defaultsKey = "showFurigana"

    /// The stored setting; on until switched off.
    public static func isOn(in defaults: UserDefaults? = nil) -> Bool {
        (defaults ?? .verbKitAppGroup).object(forKey: defaultsKey) as? Bool ?? true
    }
}
