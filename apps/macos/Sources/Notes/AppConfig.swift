/// The app's configurable values.
enum AppConfig {
    /// How long typing must pause before the note is saved.
    static let autosaveDelay: Duration = .milliseconds(800)

    /// Environment variable that moves all app data, for testing.
    static let dataDirectoryVariable = "COMMONPLACE_DATA_DIR"

    static let dataFolderName = "Commonplace"
    static let libraryFolderName = "Library"
    static let stateFolderName = "State"
    static let recoveredFolderName = "recovered"
    static let logFolderName = "logs"
}
