import Foundation
import XCTest
@testable import SunTzuDailyCore

final class StrategyComicTests: XCTestCase {
    private var assets: URL {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return root.appendingPathComponent("Native/Resources/Brand.xcassets/StrategyComics")
    }

    private func readPages() throws -> [ComicPage] {
        let zlibURL = assets.appendingPathComponent("StrategyIndex.dataset/index.zlib")
        let data: Data
        if FileManager.default.fileExists(atPath: zlibURL.path) {
            data = try Data(contentsOf: zlibURL).sunTzuDecompressedZlib()
        } else {
            data = try Data(contentsOf: assets.appendingPathComponent("StrategyIndex.dataset/index.json"))
        }
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("/Users/"))
        return try JSONDecoder().decode([ComicPage].self, from: data)
    }

    func testComicIndexPreservesReaderOrderCoversAndLinks() throws {
        let pages = try readPages()
        let index = ComicIndex(pages: pages)
        XCTAssertEqual(index.byID.count, pages.count)
        XCTAssertEqual(index.byDay.count, 366)
        for page in pages {
            XCTAssertEqual(index.byID[page.id]?.chapter, page.chapter)
            if let day = page.day {
                XCTAssertEqual(index.byDay[(page.month ?? 12) * 100 + day]?.id, page.id)
            }
        }
        for chapter in ComicChapter.allCases {
            let expected = pages.filter { $0.chapter == chapter }
            let panels = expected.flatMap(\.panels)
            let volume = try XCTUnwrap(index.volumes[chapter])
            XCTAssertEqual(volume.pages.map(\.id), expected.map(\.id))
            XCTAssertEqual(volume.panels.map(\.id), panels.map(\.id))
            func cover(_ ratio: CGFloat) -> String? {
                panels.filter { $0.ratio > 1 }.min { abs($0.ratio - ratio) < abs($1.ratio - ratio) }?.id
            }
            XCTAssertEqual(volume.shelfCover, cover(3 / 2))
            XCTAssertEqual(volume.detailCover, cover(4 / 3))
        }
    }

    func testLibraryBooksPartitionChaptersInReadingOrder() {
        XCTAssertEqual(ComicBook.allCases.map { $0.chapters.count }, [13, 36])
        XCTAssertEqual(ComicBook.allCases.flatMap(\.chapters), ComicChapter.allCases)
        XCTAssertEqual(ComicBook.artOfWar.chapters.first, .assessments)
        XCTAssertEqual(ComicBook.stratagems.chapters.first, .crossing)
        XCTAssertEqual(ComicBook.allCases.map { $0.tabTitle(Locale(identifier: "zh-Hans")) }, ["孙子兵法", "三十六计"])
    }

    func testComicAccessByEntryAndEntitlement() {
        for book in ComicBook.allCases {
            let free = book.chapters.filter { ComicEntryPoint.library.allows($0, hasFullAccess: false) }
            XCTAssertEqual(free, Array(book.chapters.prefix(2)))
            let detailFree = book.chapters.filter { ComicEntryPoint.detail.allows($0, hasFullAccess: false) }
            XCTAssertEqual(detailFree, free)
            for chapter in book.chapters {
                let expectedFreeLevel: ComicAccessLevel = free.contains(chapter) ? .full : .firstSectionPreview
                XCTAssertEqual(ComicEntryPoint.library.accessLevel(for: chapter, hasFullAccess: false), expectedFreeLevel)
                XCTAssertEqual(ComicEntryPoint.detail.accessLevel(for: chapter, hasFullAccess: false), expectedFreeLevel)
                XCTAssertTrue(ComicEntryPoint.library.allows(chapter, hasFullAccess: true))
                XCTAssertTrue(ComicEntryPoint.detail.allows(chapter, hasFullAccess: true))
            }
        }
        XCTAssertEqual(ComicChapter.assessments.nextChapter, .campaign)
        XCTAssertNil(ComicChapter.intelligence.nextChapter)
        XCTAssertEqual(ComicChapter.crossing.nextChapter, .relievingZhao)
        XCTAssertNil(ComicChapter.withdrawToSurvive.nextChapter)
    }

    func testComicVolumeOrder() throws {
        let chapters = ComicChapter.allCases
        XCTAssertEqual(chapters.count, 49)
        XCTAssertEqual(ComicChapter.assessments.ordinal, 1)
        XCTAssertEqual(ComicChapter.crossing.ordinal, 1)
        XCTAssertEqual(ComicChapter.diversion.volumeGroup, 1)
        XCTAssertEqual(ComicChapter.straw.volumeGroup, 2)
        XCTAssertEqual(ComicChapter.horseRace.volumeGroup, 2)
        let keys = chapters.map { $0.volumeGroup * 100 + $0.ordinal }
        XCTAssertEqual(keys, keys.sorted())
        XCTAssertEqual(Set(keys).count, chapters.count)
        let pages = try readPages()
        XCTAssertEqual(pages.map(\.chapter), chapters.flatMap { chapter in
            pages.filter { $0.chapter == chapter }.map(\.chapter)
        })
    }

    func testCalendarLinksAndProgressKeys() throws {
        let pages = try readPages()
        let linked = pages.filter { $0.day != nil }
        XCTAssertEqual(linked.filter { $0.month == nil }.compactMap(\.day), Array(7...26))
        XCTAssertTrue(pages.allSatisfy { $0.day != nil || $0.month == nil })
        let slots = linked.compactMap { page in
            page.day.map { day in (page.month ?? 12) * 100 + day }
        }
        XCTAssertEqual(Set(slots).count, linked.count)
        XCTAssertEqual(slots.count, 366)
        XCTAssertEqual(pages.count - linked.count, 83)
        XCTAssertEqual(Set(ComicChapter.allCases.map(\.progressKey)).count, ComicChapter.allCases.count)
        XCTAssertEqual(Set(pages.map(\.chapter)), Set(ComicChapter.allCases))
        XCTAssertEqual(Set(pages.map(\.id)).count, pages.count)
        for year in [2026, 2028] {
            func link(_ month: Int, _ day: Int) throws -> ComicPage? {
                ComicPage.linked(to: try CalendarDate(year: year, month: month, day: day), in: pages)
            }
            XCTAssertEqual(try link(12, 17)?.id, "s12")
            XCTAssertEqual(try link(12, 20)?.id, "t2")
            XCTAssertEqual(try link(12, 6)?.id, "36-36-P250")
            XCTAssertEqual(try link(12, 27)?.id, "36-02-P009")
            XCTAssertEqual(try link(1, 1)?.id, "36-02-P014")
            XCTAssertEqual(try link(1, 2)?.id, "36-11-P072")
            XCTAssertEqual(try link(1, 8)?.id, "36-11-P078")
            XCTAssertEqual(try link(1, 9)?.id, "SZ-02-P016")
            XCTAssertEqual(try link(1, 19)?.id, "SZ-02-P026")
            XCTAssertEqual(try link(1, 20)?.id, "36-03-P015")
            XCTAssertEqual(try link(1, 26)?.id, "36-03-P021")
            XCTAssertEqual(try link(1, 27)?.id, "36-04-P022")
            XCTAssertEqual(try link(2, 2)?.id, "36-04-P028")
            if year == 2028 {
                XCTAssertEqual(try link(2, 29)?.id, "36-08-P056")
            } else {
                XCTAssertThrowsError(try CalendarDate(year: year, month: 2, day: 29))
            }
            for page in linked {
                let day = try XCTUnwrap(page.day)
                if year == 2026 && page.month == 2 && day == 29 { continue }
                XCTAssertEqual(try link(page.month ?? 12, day)?.id, page.id)
            }
            XCTAssertEqual(try link(11, 17)?.id, "36-34-P234")
            XCTAssertEqual(try link(11, 28)?.id, "SZ-13-P218")
        }
    }

    func testLibraryOnlySectionsStayInReadingOrder() throws {
        let pages = try readPages()
        let chapter = pages.filter { $0.chapter == .tigerMountain }
        XCTAssertEqual(chapter.map(\.id), (101...107).map { "36-15-P\($0)" })
        XCTAssertEqual(chapter.filter { $0.day == nil }.map(\.id),
                       ["36-15-P102", "36-15-P104", "36-15-P106"])
        for (offset, pageNumber) in [101, 103, 105, 107].enumerated() {
            let date = try CalendarDate(year: 2028, month: 4, day: 17 + offset)
            XCTAssertEqual(ComicPage.linked(to: date, in: pages)?.id, "36-15-P\(pageNumber)")
        }
    }

    func testCompleteChaptersAndLocalArtwork() throws {
        let pages = try readPages()
        let panels = pages.flatMap(\.panels)
        XCTAssertEqual(pages.count, 449)
        XCTAssertEqual(panels.count, 2_017)
        XCTAssertEqual(pages.filter { $0.chapter == .assessments }.flatMap(\.panels).count, 61)
        XCTAssertEqual(pages.filter { $0.chapter == .crossing }.flatMap(\.panels).count, 35)
        XCTAssertEqual(pages.filter { $0.chapter == .relievingZhao }.flatMap(\.panels).count, 28)
        XCTAssertEqual(pages.filter { $0.chapter == .horseRace }.flatMap(\.panels).count, 31)
        XCTAssertEqual(pages.filter { $0.chapter == .campaign }.flatMap(\.panels).count, 50)
        XCTAssertEqual(pages.filter { $0.chapter == .borrowedBlade }.flatMap(\.panels).count, 34)
        XCTAssertEqual(pages.filter { $0.chapter == .waiting }.flatMap(\.panels).count, 34)
        XCTAssertEqual(pages.filter { $0.chapter == .opportunity }.flatMap(\.panels).count, 35)
        XCTAssertEqual(pages.filter { $0.chapter == .diversion }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .straw }.flatMap(\.panels).count, 34)
        XCTAssertEqual(pages.filter { $0.chapter == .chencang }.flatMap(\.panels).count, 34)
        XCTAssertEqual(pages.filter { $0.chapter == .acrossRiver }.flatMap(\.panels).count, 31)
        XCTAssertEqual(pages.filter { $0.chapter == .hiddenBlade }.flatMap(\.panels).count, 35)
        XCTAssertEqual(pages.filter { $0.chapter == .smallOpening }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .stirGrass }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .borrowName }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .releaseCaptive }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .brickJade }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .captureLeader }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .removeFuel }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .troubledWater }.flatMap(\.panels).count, 30)
        XCTAssertEqual(pages.filter { $0.chapter == .cicadaShell }.flatMap(\.panels).count, 27)
        XCTAssertEqual(pages.filter { $0.chapter == .closeTheGate }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .distantAllies }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .borrowPassage }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .replaceBeams }.flatMap(\.panels).count, 29)
        XCTAssertEqual(pages.filter { $0.chapter == .indirectWarning }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .feignedIgnorance }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .removeLadder }.flatMap(\.panels).count, 30)
        XCTAssertEqual(pages.filter { $0.chapter == .flowersOnTree }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .guestBecomesHost }.flatMap(\.panels).count, 27)
        XCTAssertEqual(pages.filter { $0.chapter == .beautyStratagem }.flatMap(\.panels).count, 28)
        XCTAssertEqual(pages.filter { $0.chapter == .emptyFort }.flatMap(\.panels).count, 32)
        XCTAssertEqual(pages.filter { $0.chapter == .counterEspionage }.flatMap(\.panels).count, 29)
        XCTAssertEqual(pages.filter { $0.chapter == .selfInflictedWound }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .linkedStratagems }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .withdrawToSurvive }.flatMap(\.panels).count, 33)
        XCTAssertEqual(pages.filter { $0.chapter == .planningAttack }.flatMap(\.panels).count, 58)
        XCTAssertEqual(pages.filter { $0.chapter == .disposition }.flatMap(\.panels).count, 56)
        XCTAssertEqual(pages.filter { $0.chapter == .momentum }.flatMap(\.panels).count, 72)
        XCTAssertEqual(pages.filter { $0.chapter == .weaknessAndStrength }.flatMap(\.panels).count, 90)
        XCTAssertEqual(pages.filter { $0.chapter == .maneuvering }.flatMap(\.panels).count, 90)
        XCTAssertEqual(pages.filter { $0.chapter == .nineVariations }.flatMap(\.panels).count, 42)
        XCTAssertEqual(pages.filter { $0.chapter == .onTheMarch }.flatMap(\.panels).count, 86)
        XCTAssertEqual(pages.filter { $0.chapter == .terrain }.flatMap(\.panels).count, 63)
        XCTAssertEqual(pages.filter { $0.chapter == .nineGrounds }.flatMap(\.panels).count, 123)
        XCTAssertEqual(pages.filter { $0.chapter == .fireAttack }.flatMap(\.panels).count, 41)
        XCTAssertEqual(pages.filter { $0.chapter == .intelligence }.flatMap(\.panels).count, 40)
        XCTAssertEqual(Set(panels.map(\.id)).count, panels.count)
        XCTAssertEqual(Set(panels.map(\.sourceID)).count, panels.count)
        for page in pages {
            XCTAssertTrue(page.panels.contains { $0.id == page.cover })
            for text in [page.title, page.quote, page.meaning, page.modern, page.example] {
                XCTAssertFalse(text.zh.isEmpty || text.en.isEmpty, page.id)
            }
        }
        for panel in panels {
            XCTAssertGreaterThan(panel.ratio, 0)
            let file = assets.appendingPathComponent("Comic-\(panel.id).dataset/\(panel.id).avif")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), panel.id)
        }
    }

    func testRecoveredDialogueAndReadingOrder() throws {
        let pages = try readPages()
        let date = try CalendarDate(year: 2028, month: 9, day: 17)
        let page = try XCTUnwrap(ComicPage.linked(to: date, in: pages))
        XCTAssertEqual(page.id, "SZ-10-P160")
        let armor = try XCTUnwrap(page.panels.first { $0.sourceID == "SZ-10-P160-F02" })
        let line = try XCTUnwrap(armor.lines.first { $0.type == .speech })
        XCTAssertEqual(line.speakerID, "veteran-general")
        XCTAssertEqual(line.text.zh, "你父母尚在，穿我的甲，一定要活下去。")
        XCTAssertFalse(line.text.en.isEmpty)
        let river = try XCTUnwrap(pages.first { $0.id == "36-04-P024" })
        XCTAssertEqual(river.panels.count, 5)
        XCTAssertEqual(river.panels[2].lines.first?.speakerID, "chu-infantry")
        XCTAssertEqual(river.panels[3].lines.first?.speakerID, "qin-soldier")
    }

    func testLocalizedDialogueAndPlacement() throws {
        let lines = try readPages().flatMap(\.panels).flatMap(\.lines)
        XCTAssertEqual(Set(lines.map(\.id)).count, lines.count)
        let baseline = lines.filter { $0.id.hasPrefix("SZ-01-") || $0.id.hasPrefix("36-01-") }
        XCTAssertEqual(baseline.count, 163)
        XCTAssertEqual(baseline.filter { $0.type == .speech }.count, 61)
        XCTAssertEqual(baseline.filter { $0.type == .inscription }.count, 27)
        for line in lines {
            XCTAssertFalse(line.text.zh.isEmpty || line.text.en.isEmpty, line.id)
            if let mark = line.mark {
                XCTAssertTrue(mark.size > 0 && mark.size < 1, line.id)
                XCTAssertTrue(mark.angle.isFinite, line.id)
            }
            guard line.type == .speech else { continue }
            XCTAssertNotNil(line.speakerID)
            XCTAssertNotNil(line.speaker)
            XCTAssertNotNil(line.anchor)
            XCTAssertNotNil(line.zh)
            // The four English calls in s44 are captions in the approved layout.
            if line.en == nil { XCTAssertTrue(line.id.hasPrefix("SZ-01-P004-F04-")) }
            for bubble in [line.zh, line.en].compactMap({ $0 }) {
                XCTAssertGreaterThan(bubble.width, 0)
                XCTAssertGreaterThanOrEqual(bubble.left, 0)
                XCTAssertLessThanOrEqual(bubble.left + bubble.width, 1)
                XCTAssertTrue(bubble.bottom.isFinite)
            }
        }
    }
}
