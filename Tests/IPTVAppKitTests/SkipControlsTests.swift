import Testing
import Foundation
import IPTVCore
@testable import IPTVAppKit

@MainActor private func controls(_ marks: SkipMarks = SkipMarks(), saved: SavedBox = SavedBox(), noticeSeconds: Double = 0.05) -> SkipControls {
    SkipControls(marks: marks, noticeSeconds: noticeSeconds) { saved.value.append($0) }
}
final class SavedBox: @unchecked Sendable { var value: [SkipMarks] = [] }

@MainActor @Test func theOfferFollowsThePositionAndTheMarks() {
    let c = controls(SkipMarks(introStart: 10, introEnd: 100, creditsLen: 60))
    c.update(position: 5, duration: 1500);    #expect(c.offer == nil)
    c.update(position: 20, duration: 1500);   #expect(c.offer == .intro(to: 100))
    c.update(position: 300, duration: 1500);  #expect(c.offer == nil)
    c.update(position: 1450, duration: 1500); #expect(c.offer == .credits)
}

@MainActor @Test func markingSavesAndShowsTheOfferAtOnce() async throws {
    let box = SavedBox(), c = controls(saved: box)
    c.markIntroEnd(position: 90, duration: 1500)
    #expect(c.marks.introEnd == 90 && box.value.last?.introEnd == 90 && c.notice == .saved)
    c.update(position: 10, duration: 1500)
    #expect(c.offer == .intro(to: 90))
    c.markCredits(position: 1400, duration: 1500)
    #expect(c.marks.creditsLen == 100)
    try await Task.sleep(for: .milliseconds(200))
    #expect(c.notice == nil)                                         // the message goes away by itself
}

@MainActor @Test func aMarkThatMakesNoSenseIsRefusedAndNothingIsSaved() {
    let box = SavedBox(), c = controls(saved: box)
    c.markCredits(position: 100, duration: 1500)                     // credits in the first half
    #expect(c.notice == .refused && box.value.isEmpty && c.marks.isEmpty)
}

@MainActor @Test func forgettingClearsEverything() {
    let box = SavedBox(), c = controls(SkipMarks(introEnd: 90, creditsLen: 80), saved: box)
    c.update(position: 10, duration: 1500); #expect(c.offer != nil)
    c.forget()
    #expect(c.marks.isEmpty && c.offer == nil && box.value.last?.isEmpty == true)
}

@MainActor @Test func theKeeperAppliesTheSavedSpeedAndSubtitleOnceAndSavesTheUsersChanges() {
    final class Box: @unchecked Sendable { var saved: [SeriesPrefs] = [] }
    let box = Box()
    let k = SeriesPrefsKeeper(prefs: SeriesPrefs(speed: 1.5, subtitle: .language("heb"))) { box.saved.append($0) }
    #expect(k.speed == 1.5)
    let tracks: [(id: Int, lang: String?, title: String?)] = [(1, "eng", nil), (2, "heb", nil)]
    #expect(k.subtitleToApply(tracks: []) == nil)                       // the tracks are not there yet: wait
    #expect(k.subtitleToApply(tracks: tracks) == .track(2))
    #expect(k.subtitleToApply(tracks: tracks) == nil)                   // only once per episode
    k.speedChanged(2)
    #expect(box.saved.last?.speed == 2 && k.speed == 2)
    k.speedChanged(1)
    #expect(box.saved.last?.speed == nil && k.speed == 1)               // normal speed is "no choice"
    k.subtitleChosen(lang: "eng", title: nil)
    #expect(box.saved.last?.subtitle == .language("eng"))
    k.subtitleChosen(lang: nil, title: nil, off: true)
    #expect(box.saved.last?.subtitle == SubtitleChoice.off)
}

@MainActor @Test func aChoiceMadeByTheUserIsNotOverriddenByTheSavedOne() {
    let k = SeriesPrefsKeeper(prefs: SeriesPrefs(subtitle: .language("heb"))) { _ in }
    k.subtitleChosen(lang: "eng", title: nil)                           // the user picked English before the tracks were listed
    #expect(k.subtitleToApply(tracks: [(1, "eng", nil), (2, "heb", nil)]) == nil)
}
