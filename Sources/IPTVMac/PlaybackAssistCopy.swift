import Foundation

// New experimental playback strings in English / Arabic; the rest of the
// existing app's localization resources remain untouched.
func assistText(_ english: String, _ arabic: String) -> String {
    l10nBundle.preferredLocalizations.first?.hasPrefix("ar") == true ? arabic : english
}
