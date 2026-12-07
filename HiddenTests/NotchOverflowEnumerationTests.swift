import XCTest
@testable import Hidden_Bar

/// Contract: NotchOverflowController.collectExtras asks every running app for
/// its menu-bar extras at the same time and returns what they answer in
/// running-app order.
/// Serves: the user who clicks "Show Notch Items" and expects the menu now.
/// Asking one app after another made the menu wait for the sum of every app's
/// latency: about 15 s on a session with ten helpers that never answer.
/// Behaviors covered (2): a slow app does not hold up the next one, and the
/// result keeps running-app order when later apps answer first.
/// Mock boundary: the per-app read is injected, standing in for the live
/// AXUIElement round-trip, which needs a real Accessibility-permitted process.
final class NotchOverflowEnumerationTests: XCTestCase {

    // Given two apps, the first of which answers only once the second has been asked
    // When collecting their extras
    // Then both answer: the walk does not wait for one app before asking the next
    func test_slowApp_doesNotHoldUpTheNextApp() {
        let secondAppWasAsked = DispatchSemaphore(value: 0)

        let extras = NotchOverflowController.collectExtras(count: 2) { index -> [String] in
            if index == 0 {
                let answeredInTime = secondAppWasAsked.wait(timeout: .now() + 2) == .success
                return [answeredInTime ? "first" : "first, after waiting alone"]
            }
            secondAppWasAsked.signal()
            return ["second"]
        }

        XCTAssertEqual(extras, ["first", "second"],
                       "the second app must be asked while the first is still answering, or one hung app stalls the menu")
    }

    // Given three apps where the first one answers last
    // When collecting their extras
    // Then the result is still in running-app order, each app's extras together
    func test_laterAppsAnsweringFirst_keepRunningAppOrder() {
        let extras = NotchOverflowController.collectExtras(count: 3) { index -> [String] in
            if index == 0 { Thread.sleep(forTimeInterval: 0.05) }
            return ["app\(index) left", "app\(index) right"]
        }

        XCTAssertEqual(extras, ["app0 left", "app0 right", "app1 left", "app1 right", "app2 left", "app2 right"],
                       "the menu's order must not depend on which app happened to answer first")
    }
}
