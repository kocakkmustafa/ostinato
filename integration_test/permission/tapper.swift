import XCTest

// Taps the system's permission windows of the app under trial. host.py writes
// "allow" or "deny" into <TAPPER_DIR>/request; for each window tapped this
// writes its words into <TAPPER_DIR>/answered and removes the request.
final class TapperUITests: XCTestCase {
    func testAnswerPermissionWindows() throws {
        // One stale query must not end the tapper for the cases that follow.
        continueAfterFailure = true
        let environment = ProcessInfo.processInfo.environment
        let directory = try XCTUnwrap(environment["TAPPER_DIR"])
        let app = XCUIApplication(bundleIdentifier: try XCTUnwrap(environment["TAPPER_APP"]))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let files = FileManager.default
        let request = directory + "/request"
        let answered = directory + "/answered"
        files.createFile(atPath: directory + "/ready", contents: nil)
        let end = Date().addingTimeInterval(1500)
        var healthOn = false
        var waited = 0
        while Date() < end && !files.fileExists(atPath: directory + "/stop") {
            guard let word = try? String(contentsOfFile: request, encoding: .utf8),
                  !files.fileExists(atPath: answered) else {
                Thread.sleep(forTimeInterval: 0.5)
                waited = 0
                healthOn = false
                continue
            }
            let allow = word.trimmingCharacters(in: .whitespacesAndNewlines) == "allow"
            var said: String?
            let alert = springboard.alerts.firstMatch
            if alert.exists {
                let labels = allow
                    ? ["Allow", "Allow While Using App", "Allow Full Access", "OK", "Continue"]
                    : ["Don’t Allow", "Don't Allow", "Cancel"]
                if let button = labels.map({ alert.buttons[$0] }).first(where: { $0.exists }) {
                    // Read the words before the tap: the alert is gone after it.
                    let words = "alert: " + alert.label
                    button.tap()
                    said = words
                }
            } else {
                // The Health sheet is no alert: switches on top, then a button.
                let all = app.descendants(matching: .any).matching(
                    NSPredicate(format: "label == 'Turn On All'")).firstMatch
                if allow && !healthOn && all.exists && all.isHittable {
                    all.tap()
                    healthOn = true
                } else if healthOn || (!allow && all.exists) {
                    let labels = allow ? ["Allow"] : ["Don’t Allow", "Don't Allow"]
                    if let button = labels.map({ app.buttons[$0].firstMatch })
                        .first(where: { $0.exists && $0.isEnabled }) {
                        button.tap()
                        said = "health sheet"
                        // After a refusal Health says where to change it.
                        let ok = app.buttons["OK"].firstMatch
                        if !allow && ok.waitForExistence(timeout: 5) { ok.tap() }
                    }
                }
            }
            if let said {
                try said.write(toFile: answered, atomically: true, encoding: .utf8)
                try? files.removeItem(atPath: request)
                waited = 0
                Thread.sleep(forTimeInterval: 1.5)
            } else {
                waited += 1
                // For the log of a red run: what is on the screen.
                if waited == 40 {
                    print("TAPPER springboard: \(springboard.debugDescription)")
                    print("TAPPER app: \(app.debugDescription)")
                }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
    }
}
