// Test only: does a notice posted the way MediaAccessibility does it reach NotificationCenter.default?
import Foundation
import MediaAccessibility
let name = kMACaptionAppearanceSettingsChangedNotification!
var modern = 0, classic = 0
let token = NotificationCenter.default.addObserver(
    forName: Notification.Name(name as String), object: nil, queue: .main) { _ in modern += 1 }
CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(), nil,
    { _, _, _, _, _ in classic += 1 }, name, nil, .deliverImmediately)
CFNotificationCenterPostNotification(CFNotificationCenterGetLocalCenter(), CFNotificationName(name), nil, nil, true)
RunLoop.main.run(until: Date().addingTimeInterval(1))
print("posted through Core Foundation: NotificationCenter.default got", modern, "- Core Foundation observer got", classic)
// The real thing: change a caption setting and see who hears of it.
let (m, c) = (modern, classic)
let old = MACaptionAppearanceGetDisplayType(.user)
MACaptionAppearanceSetDisplayType(.user, old == .alwaysOn ? .automatic : .alwaysOn)
RunLoop.main.run(until: Date().addingTimeInterval(3))
print("real setting changed: NotificationCenter.default got", modern - m, "- Core Foundation observer got", classic - c)
MACaptionAppearanceSetDisplayType(.user, old)
_ = token
