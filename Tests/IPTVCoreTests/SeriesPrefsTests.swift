import Foundation
import Testing
@testable import IPTVCore

@Test func aSavedLanguageFindsItsTrackInTheNextEpisode() {
    let tracks: [(id: Int, lang: String?, title: String?)] = [(1, "eng", nil), (2, "heb", "Hebrew"), (3, nil, "Commentary")]
    #expect(SeriesPrefsLogic.action(for: .language("heb"), tracks: tracks) == .track(2))
    #expect(SeriesPrefsLogic.action(for: .language("HEB"), tracks: tracks) == .track(2))          // case does not matter
    #expect(SeriesPrefsLogic.action(for: .language("commentary"), tracks: tracks) == .track(3))   // a track without a language is found by its title
    #expect(SeriesPrefsLogic.action(for: .language("fra"), tracks: tracks) == nil)                // not in this episode: the default stays
    #expect(SeriesPrefsLogic.action(for: .off, tracks: tracks) == .off)
    #expect(SeriesPrefsLogic.action(for: nil, tracks: tracks) == nil)
}

@Test func theChoiceOfATrackIsItsLanguageOrItsTitle() {
    #expect(SubtitleChoice.of(lang: " HEB ", title: "x") == .language("heb"))
    #expect(SubtitleChoice.of(lang: nil, title: "Commentary") == .language("commentary"))
    #expect(SubtitleChoice.of(lang: "", title: nil) == nil)
}


@Test func seriesPrefsRoundTripKeepsLanguageAndOff() throws {
    for value in [SeriesPrefs(speed: 1.5, subtitle: .language("ara")), SeriesPrefs(subtitle: .off), SeriesPrefs()] {
        let data = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(SeriesPrefs.self, from: data) == value)
    }
}
