import Foundation
import XCTest
#if os(iOS)
import SwiftUI
#endif
@testable import SunTzuDailyCore

final class SunTzuThemeTests: XCTestCase {
    private let motion = SunTzuInteraction()

    #if os(iOS)
    func testThemeEnvironmentStaysCompact() {
        // Repeated in nested view builders. Leave headroom without allowing full sections inline.
        XCTAssertLessThanOrEqual(MemoryLayout<Environment<SunTzuTheme>>.stride, 256)
    }

    func testEditingThemeCopyDoesNotChangeOriginal() {
        let original = SunTzuTheme()
        var edited = original
        edited.metrics.gap += 4
        edited.onboarding.illustration.iconRadius += 2
        edited.motion.snapDuration += 1
        XCTAssertEqual(edited.metrics.gap, original.metrics.gap + 4)
        XCTAssertEqual(edited.onboarding.illustration.iconRadius, original.onboarding.illustration.iconRadius + 2)
        XCTAssertEqual(edited.motion.snapDuration, original.motion.snapDuration + 1)
    }
    #endif

    func testNavigationOrderAndSections() {
        let chinese = Locale(identifier: "zh-Hans")
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(SunTzuTab.allCases, [.today, .library, .playbook, .wallpaper, .settings])
        XCTAssertEqual(SunTzuTab.allCases.map { $0.title(chinese) }, ["今日", "漫画", "锦囊", "壁纸", "设置"])
        XCTAssertEqual(SunTzuTab.allCases.map { $0.title(english) }, ["Today", "Comics", "Playbook", "Wallpaper", "Settings"])
        XCTAssertEqual(SunTzuTab.playbook.title(Locale(identifier: "zh-Hant")), "錦囊")
        XCTAssertEqual(SunTzuTab.library.pageTitle(chinese), "原创漫画")
        XCTAssertEqual(SunTzuTab.library.pageTitle(english), "Original Comics")
        XCTAssertEqual(SunTzuTab.wallpaper.pageTitle(chinese), "高清壁纸")
        XCTAssertEqual(SunTzuTab.wallpaper.pageTitle(english), "HD Wallpapers")
        XCTAssertEqual(SunTzuReadingSection.allCases.map { $0.title(chinese) }, ["古义", "今读", "案例"])
    }

    func testPurchaseArrowCycle() {
        let period = motion.arrowPeriod
        XCTAssertEqual(motion.arrowProgress(elapsed: -1), 0)
        XCTAssertEqual(motion.arrowProgress(elapsed: 0), 0)
        XCTAssertEqual(motion.arrowProgress(elapsed: period / 2), 1, accuracy: 0.0001)
        XCTAssertEqual(motion.arrowProgress(elapsed: period), 0, accuracy: 0.0001)
        XCTAssertEqual(motion.arrowProgress(elapsed: period * 1.25), 0.5, accuracy: 0.0001)
    }

    func testPurchaseArrowInvalidDuration() {
        var value = motion
        value.arrowPeriod = 0
        XCTAssertEqual(value.arrowProgress(elapsed: 1), 0)
        value.arrowPeriod = 4
        XCTAssertEqual(value.arrowProgress(elapsed: 2), 1, accuracy: 0.0001)
        XCTAssertEqual(value.arrowProgress(elapsed: .infinity), 0)
    }

    func testAxisAndPull() {
        XCTAssertNil(motion.axis(for: CGSize(width: 3, height: 4)))
        XCTAssertEqual(motion.axis(for: CGSize(width: 15, height: -8)), .horizontal)
        XCTAssertEqual(motion.axis(for: CGSize(width: 6, height: -15)), .vertical)
        // After a vertical lock, later horizontal movement cannot change the date.
        for dy: CGFloat in [80, -67, -68] {
            let result = motion.result(axis: .vertical, delta: CGSize(width: 120, height: dy),
                                       velocityX: 900, width: 346)
            XCTAssertEqual(result, dy == -68 ? .expand : .returnToStack)
        }
    }

    func testSwipeDistanceDirectionAndFlick() {
        func swipe(_ dx: CGFloat, _ speed: CGFloat = 0, width: CGFloat = 346) -> SunTzuInteraction.Result {
            motion.result(axis: .horizontal, delta: CGSize(width: dx, height: -90), velocityX: speed, width: width)
        }
        XCTAssertEqual(swipe(80), .change(.previous))
        XCTAssertEqual(swipe(-80), .change(.next))
        XCTAssertEqual(swipe(80, width: 500), .returnToStack)
        XCTAssertEqual(swipe(-31, -900), .returnToStack)
        XCTAssertEqual(swipe(-40, 900), .returnToStack)
        XCTAssertEqual(swipe(-40, -900), .change(.next))
        XCTAssertEqual(swipe(50, 700), .change(.previous))
        XCTAssertEqual(swipe(160, width: 0), .returnToStack)
    }

    func testDialArcAndDeadZone() {
        func value(_ x: CGFloat, _ y: CGFloat) -> Int {
            motion.dialValue(x: x, y: y, range: 14...26, current: 18)
        }
        XCTAssertEqual(value(-1, 1), 14)
        XCTAssertEqual(value(0, -1), 20)
        XCTAssertEqual(value(1, 1), 26)
        XCTAssertEqual(value(0, 1), 18)
        XCTAssertEqual(value(0, 0), 18)
    }
}
