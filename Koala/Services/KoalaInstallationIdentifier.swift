import Foundation

enum KoalaInstallationIdentifier {
    private static let defaultsKey = "koala.installation-id.v1"
    private static let legacyObjectHuntKey = "objectHuntVerificationInstallationID"

    static func current(defaults: UserDefaults = .standard) -> UUID {
        if let storedValue = defaults.string(forKey: defaultsKey),
           let storedID = UUID(uuidString: storedValue) {
            return storedID
        }

        if let legacyValue = defaults.string(forKey: legacyObjectHuntKey),
           let legacyID = UUID(uuidString: legacyValue) {
            defaults.set(legacyID.uuidString.lowercased(), forKey: defaultsKey)
            return legacyID
        }

        let newID = UUID()
        defaults.set(newID.uuidString.lowercased(), forKey: defaultsKey)
        return newID
    }
}
