import AppKit
import UserNotifications

/// Posts a macOS notification whose click focuses a target app.
/// Invoked with: --message <text> --subtitle <text> --bundle <bundle-id>
/// When the user clicks the notification, macOS relaunches this app (no args)
/// and delivers the click, which opens the bundle stored in the notification.
class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    var message = ""
    var subtitle = ""
    var bundle = ""

    func applicationWillFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        var i = 1
        while i < args.count - 1 {
            switch args[i] {
            case "--message": message = args[i + 1]; i += 2
            case "--subtitle": subtitle = args[i + 1]; i += 2
            case "--bundle": bundle = args[i + 1]; i += 2
            default: i += 1
            }
        }

        if message.isEmpty {
            // Launched by a notification click: wait for the delegate callback, then quit.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { NSApp.terminate(nil) }
            return
        }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else {
                DispatchQueue.main.async { NSApp.terminate(nil) }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Claude Code"
            content.subtitle = self.subtitle
            content.body = self.message
            content.sound = .default
            content.userInfo = ["bundle": self.bundle]
            let request = UNNotificationRequest(
                identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(request) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { NSApp.terminate(nil) }
            }
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        try? Date().description.write(
            toFile: "/tmp/claude-click-proof", atomically: true, encoding: .utf8)
        if let target = response.notification.request.content.userInfo["bundle"] as? String,
            !target.isEmpty,
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target)
        {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
        completionHandler()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSApp.terminate(nil) }
    }

    // Show the banner even if this helper happens to be frontmost.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
