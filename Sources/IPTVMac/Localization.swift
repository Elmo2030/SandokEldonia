import Foundation

// Fallback to the main bundle (untranslated keys) rather than trapping if the
// resources bundle was damaged or is missing. Valid packaged localization wins.
let l10nBundle: Bundle = AppResources.resourceBundle ?? Bundle.main

func L(_ key: String) -> String { NSLocalizedString(key, bundle: l10nBundle, comment: "") }
