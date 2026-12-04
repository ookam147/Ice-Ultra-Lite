import Foundation

@main
struct MenuBarSearchPolicyTests {
    static func main() {
        var checks = 0
        func check(_ condition: Bool, _ description: String) {
            precondition(condition, description)
            checks += 1
        }

        let controlCenter = "com.apple.controlcenter"
        for title: String? in [nil, "", "Control Center", "UnknownModule"] {
            check(MenuBarSearchPolicy.displayName(namespace: controlCenter, title: title, applicationName: "Control Center") == nil,
                  "Unknown system modules must be omitted, not collapsed into Control Center")
        }
        check(MenuBarSearchPolicy.displayName(namespace: controlCenter, title: "BentoBox", applicationName: "Control Center") == "Control Center", "Recognize the real Control Center item")
        check(MenuBarSearchPolicy.displayName(namespace: controlCenter, title: "Bluetooth", applicationName: "Control Center") == "Bluetooth", "Name known modules")
        check(MenuBarSearchPolicy.displayName(namespace: "com.apple.systemuiserver", title: nil, applicationName: "SystemUIServer") == nil, "Omit unnamed SystemUIServer modules")
        check(MenuBarSearchPolicy.displayName(namespace: "com.apple.systemuiserver", title: "TimeMachineMenuExtra.TMMenuExtraHost", applicationName: "SystemUIServer") == "Time Machine", "Recognize Sequoia Time Machine")
        check(MenuBarSearchPolicy.displayName(namespace: "org.example.app", title: nil, applicationName: "Example App") == "Example App", "Third-party items remain searchable without window titles")
        check(MenuBarSearchPolicy.displayName(namespace: nil, title: nil, applicationName: "Example") == "Example", "A missing bundle identifier must not hide third-party applications")
        check(MenuBarSearchPolicy.matches("Clash Verge", query: "VERGE"), "Native search ignores case")
        check(MenuBarSearchPolicy.matches("Café", query: "cafe"), "Native search handles diacritics")
        check(MenuBarSearchPolicy.matches("Fast User Switching", query: "user switching"), "Substring search")
        check(MenuBarSearchPolicy.matches("WeChat", query: " \n "), "Blank queries show all identifiable items")
        check(!MenuBarSearchPolicy.matches("WeChat", query: "wechatx"), "Do not retain fuzzy matching for blank or mismatched queries")
        check(!MenuBarSearchPolicy.matches("Clash Verge", query: "clsh"), "Do not retain fuzzy matching")

        // Equal display names and persistent infos must not imply equal runtime identities.
        let first = MenuBarSearchIdentity(windowID: 100, ownerPID: 10)
        let second = MenuBarSearchIdentity(windowID: 101, ownerPID: 10)
        let restarted = MenuBarSearchIdentity(windowID: 100, ownerPID: 20)
        check(Set([first, second]).count == 2, "Two windows from one process stay distinct")
        check(first != restarted, "Do not activate a reused window ID owned by a restarted process")
        check(MenuBarSearchPolicy.selection(keeping: second, available: [first, second]) == second, "Preserve a valid selection on refresh")
        check(MenuBarSearchPolicy.selection(keeping: first, available: [second, first]) == first, "Preserve selection when rows reorder")
        check(MenuBarSearchPolicy.selection(keeping: first, available: [second]) == second, "Move selection away from a removed or filtered item")
        check(MenuBarSearchPolicy.selection(keeping: first, available: []) == nil, "An empty result has no actionable selection")
        check(MenuBarSearchPolicy.selection(keeping: first, available: [restarted, second]) == restarted, "A replacement receives a fresh identity")
        print("Passed \(checks) search regression checks")
    }
}
