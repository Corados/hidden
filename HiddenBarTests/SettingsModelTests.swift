//
//  SettingsModelTests.swift
//  HiddenBarTests
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import XCTest

/// Contract: the Settings window's decisions, per build. Runs in both schemes,
/// so `SettingsBuild.current` is the App Store build in one run and the direct
/// build in the other.
/// Serves: SettingsModel.swift (tabs, status card state, auto-hide popup, preview edge).
/// Mock boundary: none; pure values.
final class SettingsModelTests: XCTestCase {

    // MARK: tabs per build

    // Given this test bundle's build flags
    // When listing the Settings tabs on macOS 27 with the Icons pane registered
    // Then the direct build shows it second and the App Store build never shows it
    func test_currentBuild_tabsMatchItsFlags() {
        let tabs = SettingsTab.visibleTabs(build: .current, osMajorVersion: 27, menuBarAppsAvailable: true)
        #if HIDDENBAR_NATIVE_VISIBILITY
        XCTAssertEqual(SettingsBuild.current, .direct)
        XCTAssertEqual(tabs, [.general, .menuBarApps, .appearance, .advanced, .about])
        #else
        XCTAssertEqual(SettingsBuild.current, .appStore)
        XCTAssertEqual(tabs, [.general, .appearance, .advanced, .about])
        #endif
    }

    // Given each build, OS and registration
    // When listing the tabs
    // Then Icons needs all three: direct build, macOS 27, the pane registered
    func test_menuBarAppsTab_onlyWithPinnedSections() {
        let base: [SettingsTab] = [.general, .appearance, .advanced, .about]
        XCTAssertEqual(SettingsTab.visibleTabs(build: .direct, osMajorVersion: 27, menuBarAppsAvailable: false), base)
        XCTAssertEqual(SettingsTab.visibleTabs(build: .direct, osMajorVersion: 26, menuBarAppsAvailable: true), base)
        XCTAssertEqual(SettingsTab.visibleTabs(build: .appStore, osMajorVersion: 27, menuBarAppsAvailable: true), base)
        XCTAssertEqual(SettingsTab.visibleTabs(build: .direct, osMajorVersion: 28, menuBarAppsAvailable: true),
                       [.general, .menuBarApps, .appearance, .advanced, .about])
    }

    // MARK: status card

    // Given every combination of build, OS, install location and permission
    // When picking the status card
    // Then macOS 26 is always fine, the App Store build on 27 says so, and the
    //      direct build asks for the move before the permission
    func test_statusCard_picksTheMostBlockingState() {
        func status(_ build: SettingsBuild, _ os: Int, inApplications: Bool = true, axMissing: Bool = false) -> SettingsStatus {
            SettingsStatus.resolve(build: build, osMajorVersion: os, runsFromApplicationsFolder: inApplications, accessibilityMissing: axMissing)
        }
        XCTAssertEqual(status(.direct, 26, inApplications: false, axMissing: true), .working)
        XCTAssertEqual(status(.appStore, 26), .working)
        XCTAssertEqual(status(.appStore, 27), .appStoreOnMacOS27)
        XCTAssertEqual(status(.appStore, 27, inApplications: false, axMissing: true), .appStoreOnMacOS27)
        XCTAssertEqual(status(.direct, 27), .working)
        XCTAssertEqual(status(.direct, 27, axMissing: true), .needsAccessibility)
        XCTAssertEqual(status(.direct, 27, inApplications: false), .outsideApplications)
        XCTAssertEqual(status(.direct, 27, inApplications: false, axMissing: true), .outsideApplications)
        XCTAssertFalse(SettingsStatus.working.isWarning)
        XCTAssertTrue([SettingsStatus.needsAccessibility, .outsideApplications, .appStoreOnMacOS27].allSatisfy(\.isWarning))
    }

    // Given Hidden Bar opened from a translocated or temporary path
    // When the status card names the folder it runs from
    // Then it says "a temporary folder", not the random folder name ("d.")
    func test_statusCard_namesATemporaryFolderPlainly() {
        let temporary = ["/private/var/folders/ab/xyz/T/AppTranslocation/1234-ABCD/d/Hidden Bar.app",
                         "/var/folders/ab/xyz/T/Hidden Bar.app",
                         "/private/tmp/x/Hidden Bar.app",
                         "/tmp/Hidden Bar.app"]
        for path in temporary {
            XCTAssertTrue(RunningFolder.isTemporary(URL(fileURLWithPath: path)), path)
            XCTAssertEqual(RunningFolder.displayName(of: URL(fileURLWithPath: path), displayName: { _ in "d." }),
                           "a temporary folder".localized, path)
        }
        let downloads = URL(fileURLWithPath: "/Users/x/Downloads/Hidden Bar.app")
        XCTAssertFalse(RunningFolder.isTemporary(downloads))
        XCTAssertEqual(RunningFolder.displayName(of: downloads, displayName: { $0 == "/Users/x/Downloads" ? "Downloads" : "?" }), "Downloads")
    }

    // MARK: preview edge

    func test_previewBoundary_followsTheEngine() {
        XCTAssertEqual(PreviewBoundary.forEngine(native: true), .arrow)
        XCTAssertEqual(PreviewBoundary.forEngine(native: false), .separator)
        XCTAssertTrue(SettingsBuild.direct.usesNativeEngine(osMajorVersion: 27))
        XCTAssertFalse(SettingsBuild.direct.usesNativeEngine(osMajorVersion: 26))
        XCTAssertFalse(SettingsBuild.appStore.usesNativeEngine(osMajorVersion: 27))
    }

    // MARK: auto-hide popup

    // Given the stored pair (isAutoHide, delay)
    // When the popup reads it
    // Then off reads as Never, each known delay as its entry, and an unknown delay as 5 seconds like the old popup
    func test_autoHide_readsTheStoredPair() {
        XCTAssertEqual(AutoHideChoice(isAutoHide: false, seconds: 30), .never)
        for delay in AutoHideChoice.delays {
            XCTAssertEqual(AutoHideChoice(isAutoHide: true, seconds: delay), .after(seconds: delay))
        }
        XCTAssertEqual(AutoHideChoice(isAutoHide: true, seconds: 7), .after(seconds: 5))
        XCTAssertEqual(AutoHideChoice.all.count, 6)
        XCTAssertEqual(AutoHideChoice.all.first, .never)
    }

    // Given each popup entry
    // When it is picked
    // Then Never turns auto-hide off and leaves the delay alone; every other entry turns it on with its delay
    func test_autoHide_writesTheSameKeysAsBefore() {
        XCTAssertEqual(AutoHideChoice.never.stored.isAutoHide, false)
        XCTAssertNil(AutoHideChoice.never.stored.seconds)
        for choice in AutoHideChoice.all.dropFirst() {
            XCTAssertTrue(choice.stored.isAutoHide)
            let seconds = try? XCTUnwrap(choice.stored.seconds)
            XCTAssertEqual(AutoHideChoice(isAutoHide: true, seconds: seconds ?? -1), choice, "round trip for \(choice)")
            XCTAssertEqual(AutoHideChoice.all[choice.index], choice)
        }
    }
}

/// Contract: compact spacing is opt-in and reversible per key, including after an OS upgrade.
/// Serves: Advanced Settings and the current-host preference writer.
/// Mock boundary: an in-memory store stands in for both CFPreferences domains.
final class CompactSpacingTests: XCTestCase {
    private let spacing = "NSStatusItemSpacing"
    private let padding = "NSStatusItemSelectionPadding"
    private let store = MemoryStore()

    private func model(_ os: Int = 26, _ build: SettingsBuild = .direct) -> CompactSpacing {
        CompactSpacing(store: store, build: build, osMajorVersion: os)
    }

    func test_compactSpacing_freshInstall_offRemovesBothOverrides() throws {
        // Given a Mac with neither override
        let setting = model()
        XCTAssertFalse(setting.isApplied)
        // When compact spacing is enabled
        try setting.setEnabled(true)
        XCTAssertTrue(model().isApplied)
        XCTAssertEqual(store.values as? [String: Int], [spacing: 8, padding: 6])
        // Then disabling after relaunch removes the overrides and the ownership record
        try model().setEnabled(false)
        XCTAssertTrue(store.values.isEmpty)
        XCTAssertNil(store.originals)
    }

    func test_compactSpacing_valuesSetByHand_startOffAndComeBack() throws {
        // Given hand-set overrides, including ones identical to Hidden Bar's
        for pair in [[12, 10], [8, 6]] {
            store.values = [spacing: pair[0], padding: pair[1]]
            let setting = model()
            XCTAssertFalse(setting.isApplied)
            // When enabled twice and then disabled
            try setting.setEnabled(true)
            try model().setEnabled(true)
            XCTAssertEqual(store.values as? [String: Int], [spacing: 8, padding: 6])
            try model().setEnabled(false)
            // Then the first snapshot wins
            XCTAssertEqual(store.values as? [String: Int], [spacing: pair[0], padding: pair[1]])
        }
    }

    func test_compactSpacing_laterEditsSurvive_untouchedKeysRevert() throws {
        // Given one pre-existing key
        store.values = [padding: "10"]
        try model().setEnabled(true)
        XCTAssertEqual(store.values[padding] as? Int, 6)
        // When the user edits spacing and turns the switch off
        store.values[spacing] = 4
        try model().setEnabled(false)
        // Then their new value survives and the original padding type is preserved
        XCTAssertEqual(store.values[spacing] as? Int, 4)
        XCTAssertEqual(store.values[padding] as? String, "10")

        // Given another activation, when the user deletes spacing and writes padding as text
        try model().setEnabled(true)
        store.values = [padding: "6"]
        try model().setEnabled(false)
        // Then neither edit is undone
        XCTAssertNil(store.values[spacing])
        XCTAssertEqual(store.values[padding] as? String, "6")
    }

    func test_compactSpacing_onlyDirectBuildOn26TurnsOn_anUpgradeCanStillUndo() throws {
        // Given an inactive setting on an unsupported build or OS
        for setting in [model(15), model(27), model(26, .appStore)] {
            XCTAssertFalse(setting.isAvailable)
            // When asked to activate, then no store write occurs
            try setting.setEnabled(true)
            XCTAssertNil(store.originals)
            XCTAssertTrue(store.values.isEmpty)
        }
        // Given a direct-build activation on 26
        XCTAssertTrue(model().isAvailable)
        try model().setEnabled(true)
        // When switching builds or upgrading, then only the direct build can undo
        XCTAssertFalse(model(27, .appStore).isAvailable)
        try model(27, .appStore).setEnabled(false)
        XCTAssertTrue(model(27).isApplied)
        XCTAssertTrue(model(27).isAvailable)
        try model(27).setEnabled(false)
        XCTAssertTrue(store.values.isEmpty)
        XCTAssertFalse(model(27).isAvailable)
    }

    func test_compactSpacing_failedSaveOrRestore_keepsWhatRecoveryNeeds() throws {
        // Given an original value and a backup that cannot be saved
        store.values = [spacing: 12]
        store.failSave = true
        // When activation fails, then globals remain untouched
        XCTAssertThrowsError(try model().setEnabled(true))
        XCTAssertEqual(store.values as? [String: Int], [spacing: 12])
        // Given a successful activation and a failed restoration
        store.failSave = false
        try model().setEnabled(true)
        store.failUpdate = true
        XCTAssertThrowsError(try model().setEnabled(false))
        XCTAssertTrue(model().isApplied)
        // When retried, then the original state is recovered
        store.failUpdate = false
        try model().setEnabled(false)
        XCTAssertEqual(store.values as? [String: Int], [spacing: 12])
    }

    func test_compactSpacing_partialWrite_isRolledBack() {
        // Given a write that stops after changing spacing
        store.values = [spacing: 12, padding: 10]
        store.interruptActivation = true
        // When activation reports the error
        XCTAssertThrowsError(try model().setEnabled(true))
        // Then compensation restores the original state and releases ownership
        XCTAssertEqual(store.values as? [String: Int], [spacing: 12, padding: 10])
        XCTAssertNil(store.originals)
    }

    private final class MemoryStore: CompactSpacingStore {
        var originals: [String: Any]?
        var values = [String: Any]()
        var failSave = false
        var failUpdate = false
        var interruptActivation = false

        func readValues(for keys: [String]) throws -> [String: Any] {
            values.filter { keys.contains($0.key) }
        }

        func saveOriginals(_ values: [String: Any]?) throws {
            if failSave { throw CocoaError(.fileWriteNoPermission) }
            originals = values
        }

        func update(_ values: [String: Any], removing keys: [String]) throws {
            XCTAssertNotNil(originals, "Persist the backup before changing either key")
            if interruptActivation {
                interruptActivation = false
                self.values["NSStatusItemSpacing"] = values["NSStatusItemSpacing"]
                throw CocoaError(.fileWriteUnknown)
            }
            if failUpdate { throw CocoaError(.fileWriteNoPermission) }
            self.values.merge(values) { _, new in new }
            for key in keys { self.values.removeValue(forKey: key) }
        }
    }
}
