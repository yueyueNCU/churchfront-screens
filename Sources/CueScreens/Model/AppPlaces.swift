import Foundation

/// The names this copy of the app goes by on a Mac. It is made from Churchfront Screens, and a Mac may have both, so nothing
/// either one saves may be in the other's place: the library, recordings, working files, logs, settings and keychain
/// entries all go by these names. macOS keeps the settings by the bundle identifier, which is in Resources/Info.plist, and
/// the app's own name there is what keeps one from replacing the other in Applications.
///
/// The Claude connector is a program of its own and has the same names in Sources/CueScreensMCP/main.swift.
enum AppPlaces {
    /// Its folder in Documents, Movies, Application Support and Logs.
    static let folder = "knc_screens"
    static let bundleID = "com.knc.screens"
    /// What its connector is called in Claude.
    static let connector = "knc-screens"

    /// Working files that can be made again: the connector's address, soft loops.
    static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(folder)
    }
}
