import AppKit
import Observation
import Sparkle

/// Downloads updates in the background and offers to relaunch into them.
/// Sparkle verifies the signature of every update before it is installed.
@MainActor
@Observable
final class Updater: NSObject {
    enum Status: Equatable {
        case idle
        /// Found, but needs the user to start the installation.
        case available(version: String)
        /// Downloaded and verified; installed on quit or relaunch.
        case ready(version: String)
    }

    private(set) var status = Status.idle

    var checksAutomatically = true {
        didSet { controller.updater.automaticallyChecksForUpdates = checksAutomatically }
    }
    var downloadsAutomatically = true {
        didSet { controller.updater.automaticallyDownloadsUpdates = downloadsAutomatically }
    }

    @ObservationIgnored private var installAndRelaunch: (() -> Void)?
    @ObservationIgnored private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)

    func start() {
        // Sparkle needs an app bundle, which `swift run` does not provide.
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        // Respect the choice made in versions before 1.4.
        let formerKey = "checksForUpdates"
        if UserDefaults.standard.object(forKey: formerKey) != nil {
            if !UserDefaults.standard.bool(forKey: formerKey) {
                controller.updater.automaticallyChecksForUpdates = false
            }
            UserDefaults.standard.removeObject(forKey: formerKey)
        }
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
        downloadsAutomatically = controller.updater.automaticallyDownloadsUpdates
        controller.startUpdater()
    }

    /// Relaunches into a downloaded update, or lets Sparkle look for one and show its progress.
    func installOrCheck() {
        if let installAndRelaunch {
            installAndRelaunch()
        } else {
            NSApp.activate(ignoringOtherApps: true)
            controller.checkForUpdates(nil)
        }
    }
}

extension Updater: SPUUpdaterDelegate {
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        installAndRelaunch = immediateInstallHandler
        status = .ready(version: item.displayVersionString)
        return true
    }
}

extension Updater: @preconcurrency SPUStandardUserDriverDelegate {
    /// A menu bar app should not pop up windows on its own; the panel shows a banner instead.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate { status = .available(version: update.displayVersionString) }
    }

    func standardUserDriverWillFinishUpdateSession() {
        if case .available = status { status = .idle }
    }
}
