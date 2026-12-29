import Foundation
@preconcurrency import PSC

/// What the person is told. Never built from an error's own text, which can carry a name or a secret.
enum SyncMessages {
    static let signInCancelled = "Sign-in cancelled. Nothing was connected."
    static let bothKept = "This note also changed on another device. Both versions were kept."
    static let cameBack =
        "A note you deleted came back. It was kept, and Sync automatically is now off on this Mac."
    static let removedElsewhere = "This note was deleted on another device."
    static let removedGone = "That note is no longer in Removed by sync."
    static let restoreFailed = "The note was not restored."
    static func nameTaken(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        return
            "A note named \((name as NSString).deletingPathExtension) already exists. Rename it, then restore."
    }
    static func providerWait(_ until: Date) -> String {
        "GitHub asked to wait until \(until.formatted(date: .omitted, time: .shortened))."
    }
    static func waiting(_ count: Int) -> String {
        "Sync is waiting for you: \(count) \(count == 1 ? "note" : "notes") would be deleted"
    }
    static let checking = "Checking for newer notes"

    static let signInAgain = "Sign in again."
    static let beforeDeletion = "Sync once first, so this deletion reaches your other devices."
    static let beforeChange = "Sync once first, so this change reaches your other devices."
    static let stopping = "Stopping… If the last upload has already started, it will finish first."
    static let busy = "Busy, try again."
    static let unsupportedPlace =
        "Sync cannot use the folder your notes are in, because it is reached through a link. Your notes are unchanged."
    static let notConnected = "Not connected. Connect first."
    static let cancelled = "The sync was stopped before it finished. Your notes are safe."
    static let copyHeld = "This copy is still being synced. Sync once more, then try again."
    static let keychain = "The Mac keychain could not be used. Choose Allow, then Sync again."
    static let saveFirst = "Save the open note first, then sync."
    static let failed = "Sync failed. Your notes are safe on this Mac."
    static let signInNotSaved =
        "The new sign-in could not be saved on this Mac. The earlier connection is still there."
    static let notKept =
        "The connection could not be saved on this Mac, so it was not kept. Your notes are unchanged."

    static func describe(_ error: PscError) -> String {
        switch error {
        case .Offline: "You're offline. Your notes are safe; sync when you're back online."
        case .AuthExpired: signInAgain
        case .CredentialStorage: keychain
        case .GuardUnavailable, .SyncInProgress: busy
        case .ConfirmationRequired: "Many deletions are waiting for your approval."
        case .StaleDeletionBatch: "The deletions changed. Sync again to review them."
        case .UpdateRequired: "Update Commonplace: the shared copy uses a newer format."
        case .RouteMismatch:
            "These notes are set up for another connection. Reconnect to the same one, or disconnect first."
        case .WrongScope:
            "This sync data belongs to another shared copy. Reconnect to that one, or disconnect first."
        case .PendingRecovery: "An earlier sync must finish first. Press Sync now."
        case .RateLimited: "GitHub is limiting requests. Wait a while, then sync again."
        case .QuotaExceeded: "The shared storage is full."
        case .PermissionDenied: "GitHub refused access. Check that the app is installed on this repository."
        case .PublicRepoRejected: "That repository is public. Use a private repository."
        case .FileTooLarge: "A note is too large to sync."
        case .FolderNameConflict: "That place is already used by another app."
        case .InvalidConfig(let field): invalidDetail(field)
        case .NotConnected: notConnected
        case .Cancelled: cancelled
        case .CorruptMetadata: "The shared copy's sync records are damaged. Nothing was changed."
        case .StorageError: "Sync could not read or write on this Mac. Your notes are safe."
        case .LocalCleanupFailed: "Some sync data could not be removed from this Mac."
        case .ProviderError: "GitHub returned an error. Try again later."
        @unknown default: failed
        }
    }

    /// Which detail PSC refused. `field` is one of PSC's own names, never what was typed.
    static func invalidDetail(_ field: String) -> String {
        switch field {
        case "github_repository":
            "The repository owner or name is not valid. Use only letters, digits, - _ and ., not a web address."
        case "github_branch": "The branch name is not valid."
        case "provider_client_ids": "The GitHub App client ID was not accepted."
        case "device_label": "Enter a name for this Mac."
        case "app_folder_name":
            "This repository already holds Commonplace notes under a different folder name. Use another repository or branch."
        // Named only if it has the shape of a PSC name, so no other text can reach the screen.
        case _ where field.allSatisfy { $0 == "_" || ("a"..."z").contains($0) }:
            "This is a problem in Commonplace, not in what you typed. Please report it with this name: \(field)."
        default: "This is a problem in Commonplace, not in what you typed. Please report it."
        }
    }

    static func stoppedOnItsOwn(after elapsed: Duration) -> String {
        let parts = elapsed.components
        let seconds = max(1, parts.seconds + (parts.attoseconds > 0 ? 1 : 0))
        return "The sync stopped on its own after \(seconds) second\(seconds == 1 ? "" : "s"). "
            + "Your notes are safe. Try again."
    }

    static func summarize(_ report: SyncReport) -> String {
        var text = "Sent \(report.uploaded), received \(report.downloaded), removed \(report.deleted), "
        text += "renamed \(report.renamed)."
        if !report.conflicts.isEmpty {
            text += " Conflicts: \(report.conflicts.count). Both versions were kept."
        }
        if !report.unavailableFiles.isEmpty { text += " Shared copy disappeared; your copy was kept." }
        // The app's own files stay behind on every sync, so they are no news.
        let left = report.unsupportedFiles.filter {
            !$0.split(separator: "/").contains("\(AppConfig.appFolder)")
        }
        if !left.isEmpty { text += " Files not synced: \(left.count)." }
        if report.incompleteListing || report.staleFullReconcile {
            text += " Not everything could be checked. Sync again."
        }
        return text
    }
}
