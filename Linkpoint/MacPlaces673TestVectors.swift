import Foundation

// MARK: - Places vectors (mirror cycle 673)
//
// Pins the Android PR #1093 PlacesUiLogic contract as
// translated into MacPlaces673. Pure value checks; the
// window wiring is covered by the python replica in the
// cycle record. UNVERIFIED-ON-APPLE.

enum MacPlaces673TestVectors {

    static func runAll() -> Bool {
        typealias P = MacPlaces673

        // Tabs: destinations gated on a non-blank URL.
        if P.availableTabs(destinationsUrl: "") != [.favorites, .landmarks, .history] { return false }
        if P.availableTabs(destinationsUrl: "  ") != [.favorites, .landmarks, .history] { return false }
        if P.availableTabs(destinationsUrl: "https://example.invalid")
            != [.favorites, .landmarks, .history, .destinations] { return false }
        if P.resolveSelectedTab(.destinations, destinationsUrl: "") != .favorites { return false }
        if P.resolveSelectedTab(.landmarks, destinationsUrl: "") != .landmarks { return false }

        // Teleport / favorites-bar gates.
        if P.canExecuteLocationTeleport(isConnected: false, rlvaEnabled: false, canTeleportLocation: true) { return false }
        if !P.canExecuteLocationTeleport(isConnected: true, rlvaEnabled: false, canTeleportLocation: false) { return false }
        if P.canExecuteLocationTeleport(isConnected: true, rlvaEnabled: true, canTeleportLocation: false) { return false }
        if P.shouldShowFavoritesBar(isZen: true, showFavoritesBarPref: true, rlvaEnabled: false, canTeleportLandmark: true) { return false }
        if !P.shouldShowFavoritesBar(isZen: false, showFavoritesBarPref: true, rlvaEnabled: false, canTeleportLandmark: false) { return false }

        // Sanitize caps + default name.
        if P.sanitizeLandmarkName("  Home  ") != "Home" { return false }
        if P.sanitizeLandmarkName(String(repeating: "a", count: 80)).count != 63 { return false }
        if P.sanitizeLandmarkDescription(String(repeating: "b", count: 200)).count != 127 { return false }
        if P.defaultLandmarkName(regionName: "Da Boom", parcelName: "Club", x: 128, y: 64, z: 22)
            != "Club, Da Boom (128, 64, 22)" { return false }
        if P.defaultLandmarkName(regionName: "Da Boom", parcelName: " ", x: 1, y: 2, z: 3)
            != "Da Boom (1, 2, 3)" { return false }
        if !P.canSaveLandmarkHere(isConnected: true, regionName: "Da Boom") { return false }
        if P.canSaveLandmarkHere(isConnected: true, regionName: " ") { return false }
        if P.canSaveLandmarkHere(isConnected: false, regionName: "Da Boom") { return false }

        // Inventory-backed policy over a small state:
        // Favorites(23) holds a link to the landmark in
        // Landmarks(3); Library holds a read-only landmark.
        let favFolder = MacInventoryFolder(id: "fav", parentId: "root", name: "Favorites", typeDefault: 23, version: 1)
        let lmFolder = MacInventoryFolder(id: "lm", parentId: "root", name: "Landmarks", typeDefault: 3, version: 1)
        let libFolder = MacInventoryFolder(id: "lib", parentId: nil, name: "Library", typeDefault: -1, version: 1)
        let landmark = MacInventoryItem(id: "lm1", parentId: "lm", name: "Home", assetType: 3, invType: 3, description: "Sweet", assetId: "asset1")
        let favLink = MacInventoryItem(id: "fav1", parentId: "fav", name: "Home", assetType: 24, invType: 3, description: "Sweet", assetId: "lm1")
        let libItem = MacInventoryItem(id: "lib1", parentId: "lib", name: "Library Place", assetType: 3, invType: 3, description: "", assetId: "asset2")
        let state = MacInventoryState(
            rootId: "root",
            folders: ["fav": favFolder, "lm": lmFolder, "lib": libFolder],
            items: ["fav": [favLink], "lm": [landmark], "lib": [libItem]])

        if P.favorites(in: state).map(\.id) != ["fav1"] { return false }
        if P.allLandmarks(in: state).map(\.id) != ["lm1"] { return false }
        if !P.isLandmarkPinned(landmark, favorites: [favLink], state: state) { return false }
        if P.isLandmarkPinned(libItem, favorites: [favLink], state: state) { return false }
        if P.resolveEditableLandmarkTarget(favLink, state: state).id != "lm1" { return false }
        if !P.canMutateLandmark(favLink, state: state) { return false }
        if P.canMutateLandmark(libItem, state: state) { return false }
        if P.hasTrashFolder(state) { return false }
        if P.filterLandmarks([landmark, libItem], query: "sweet").map(\.id) != ["lm1"] { return false }
        if P.filterLandmarks([landmark], query: " ").count != 1 { return false }

        return true
    }
}
