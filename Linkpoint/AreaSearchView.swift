import SwiftUI

// MARK: - Area Search floater (design §14 U-51, mirror cycle 50)
//
// The search floater + the Asset Blacklist manager, in one
// resizable desktop window (Window menu → Area Search,
// Ctrl+⌘+A, or the session screen). macOS parameters:
// mouse + keyboard input, keyboard-first tab order, Return
// submits the search, Escape dismisses the window. No iOS
// code, no touch assumptions.
//
// The view edits a query, shows the adapter's results, and
// offers the three actions — teleport-to, derender / show
// again, blacklist an asset — plus the per-row properties
// fetch for no-filter searches. It owns no session state of
// its own: the adapter owns the results, the core owns the
// query, the fetch, and both hiding sets. A disconnected
// window says "Not connected" and offers nothing against
// nothing.

struct AreaSearchView: View {
    @ObservedObject var adapter: MacAreaSearchSessionAdapter
    // The L$ payment adapter (mirror cycle 77): the per-row
    // "Pay L$" action opens the confirmed-payment modal for
    // that object. The view passes the hit's id, name, and
    // already-resolved owner name; the adapter owns the draft
    // and the pay-price load (which cannot run until the base
    // half lands — F77-B1 — so the modal honestly shows the
    // load-failed branch for objects today).
    @ObservedObject var paymentAdapter: MacPaymentSessionAdapter
    var account: String?

    @Environment(\.dismiss) private var dismiss

    @State private var query = MacAreaQuery()
    @State private var minDistanceText = ""
    @State private var maxDistanceText = ""
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !adapter.isConnected {
                notConnected
            } else {
                queryForm
                Divider()
                resultsSection
                Divider()
                blacklistSection
            }
        }
        .padding(24)
        .frame(minWidth: 560, minHeight: 520)
        .navigationTitle("Area Search")
    }

    // MARK: - Not connected

    private var notConnected: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Not connected")
                .font(.headline)
            Text("Sign in before searching — Area Search reads the live region's objects through the session, and there is no session yet.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Dismiss") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
    }

    // MARK: - Query form

    private var queryForm: some View {
        Group {
            Text("Find objects in this region")
                .font(.headline)
            TextField("Object name contains…", text: $query.name)
                .textFieldStyle(.roundedBorder)
                .help("Case-insensitive substring of the object's name.")
            TextField("Owner name contains…", text: $query.ownerName)
                .textFieldStyle(.roundedBorder)
                .help("Case-insensitive substring of the owner's resolved name.")
            TextField("Description contains…", text: $query.description)
                .textFieldStyle(.roundedBorder)
                .help("Case-insensitive substring of the object's description.")
            TextField("Owner id (UUID)…", text: $query.ownerId)
                .textFieldStyle(.roundedBorder)
                .help("Exact owner id. Blank = no filter; an unparseable id is refused before any search.")
            HStack(spacing: 8) {
                TextField("Min distance (m)", text: $minDistanceText)
                    .textFieldStyle(.roundedBorder)
                    .help("Closest distance in metres. Blank = no near bound.")
                TextField("Max distance (m)", text: $maxDistanceText)
                    .textFieldStyle(.roundedBorder)
                    .help("Farthest distance in metres. Blank = no far bound.")
            }
            if let distanceError {
                Text(distanceError)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            Toggle("Roots only", isOn: $query.rootOnly)
                .help("On: whole objects only (parentId == 0), Firestorm's \"exclude child prims\" default. Off: child prims too.")
            Toggle("Include avatars", isOn: $query.includeAvatars)
                .help("Avatars are not searchable — the simulator sends no properties for them, so an avatar hit carries no name. Off by default, as in Firestorm.")
            Toggle("Include attachments", isOn: $query.includeAttachments)
                .help("Objects parented to an avatar. Only reachable with Roots only off — attachments are children.")
            HStack(spacing: 8) {
                Button("Search") { runSearch() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(adapter.isSearching || distanceError != nil)
                    .help("Search this region. Return submits; a search with a name, owner, or description filter fetches properties for the candidates first.")
                Button("Dismiss") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if adapter.isSearching {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                Picker("Sort", selection: $adapter.sort) {
                    ForEach(MacAreaSearchSort.allCases, id: \.self) { sort in
                        Text(sort.rawValue).tag(sort)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 140)
            }
            if let error = adapter.lastError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    /// The distance fields' validation, or nil when both
    /// parse. A non-numeric distance is refused here, before
    /// any search — the core never sees it.
    private var distanceError: String? {
        if !minDistanceText.trimmingCharacters(in: .whitespaces).isEmpty,
           Double(minDistanceText) == nil {
            return "Min distance is not a number."
        }
        if !maxDistanceText.trimmingCharacters(in: .whitespaces).isEmpty,
           Double(maxDistanceText) == nil {
            return "Max distance is not a number."
        }
        return nil
    }

    private func runSearch() {
        guard distanceError == nil else { return }
        var search = query
        search.minDistance = Double(minDistanceText.trimmingCharacters(in: .whitespaces))
        search.maxDistance = Double(maxDistanceText.trimmingCharacters(in: .whitespaces))
        searchTask?.cancel()
        searchTask = Task {
            await adapter.search(query: search)
        }
    }

    // MARK: - Results

    private var resultsSection: some View {
        Group {
            HStack {
                Text("Results")
                    .font(.headline)
                Spacer()
                Text(adapter.results.isEmpty ? "No results yet" : "\(adapter.results.count) object\(adapter.results.count == 1 ? "" : "s")")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if query.hasNoFilter {
                Text("No filter set: this lists the region's objects in snapshot order. Names show only after a per-row properties fetch — a no-filter search does not fetch properties for the whole region.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if adapter.results.isEmpty {
                Text("No results — search, or widen the filters. Avatars never appear unless Include avatars is on, and terrain has no properties to match a name, owner, or description filter.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                List(adapter.results) { hit in
                    resultRow(hit)
                }
                .listStyle(.plain)
                .frame(minHeight: 160)
            }
        }
    }

    private func resultRow(_ hit: MacAreaHit) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(hit.displayName)
                .font(.body)
            Text(hit.displaySubtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
            if let description = hit.description, !description.isEmpty {
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            HStack(spacing: 8) {
                Button("Teleport") {
                    searchTask = Task { await adapter.teleportTo(hit) }
                }
                .disabled(hit.position == nil || hit.id.isEmpty)
                .help("Teleport to this region, at the object's position.")
                if hit.isDerendered {
                    Button("Show again") { adapter.underender(hit) }
                        .help("Show this object again — it was derendered this session.")
                } else {
                    Button("Derender") { adapter.derender(hit) }
                        .disabled(hit.id.isEmpty)
                        .help("Hide this object instance for the rest of the session. A re-rezzed copy gets a new id and is not hidden — blacklist an asset for that.")
                }
                if hit.name == nil, !hit.id.isEmpty {
                    Button("Fetch properties") {
                        searchTask = Task { await adapter.fetchProperties(for: hit) }
                    }
                    .help("Fetch this object's name, owner, and description — one object, not the region.")
                }
                // Confirmed L$ payment (mirror cycle 77): opens
                // the two-step payment modal for this object —
                // never a single-click transfer. Disabled while
                // the hit has no full id (a terse update before
                // its full one), the same guard as Teleport and
                // Derender. The owner name is the one Area
                // Search already resolved; the owner id arrives
                // with the fetched properties (fetchProperties).
                // Mirror cycle 86 (PR #18): the target is built
                // through the `payTarget` factory — a zero owner
                // id falls back to the fetched group id, which
                // stands in the owner slot exactly as the trunk's
                // ObjectProperties arm stores it — and a
                // group-owned hit is reported to the payment
                // adapter first, so the confirmation step
                // resolves "<Group> (Group)" / "Group-owned"
                // instead of the agent-name path.
                if let objectId = UUID(uuidString: hit.id) {
                    Button("Pay L$") {
                        if hit.isGroupOwned, let groupId = hit.groupIdUUID {
                            paymentAdapter.noteGroupOwnedObject(objectId: objectId, groupId: groupId)
                        }
                        paymentAdapter.openPaymentModal(target: .payTarget(
                            id: objectId,
                            name: hit.displayName,
                            localId: nil,
                            ownerId: hit.ownerIdUUID,
                            objectOwnerId: hit.groupIdUUID,
                            ownerName: hit.ownerName))
                    }
                    .help("Pay L$ to this object — the confirmed two-step modal; nothing is sent on this click.")
                }
                if !hit.candidateAssetIds.isEmpty {
                    Menu("Blacklist…") {
                        ForEach(hit.candidateAssetIds, id: \.self) { assetId in
                            Button("Blacklist \(macAreaSearchShortId(assetId))") {
                                adapter.blacklistAsset(assetId, from: hit)
                            }
                        }
                    }
                    .help("Blacklist one of this object's assets permanently — the asset stays hidden everywhere it appears, across relogs. The core cannot choose which asset for you.")
                } else {
                    Text("No blacklistable assets")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .help("This object has no sculpt, texture, or material assets to blacklist. Its sound is not a candidate — blacklisting hides, it does not mute.")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Asset Blacklist manager

    private var blacklistSection: some View {
        Group {
            HStack {
                Text("Asset Blacklist")
                    .font(.headline)
                Spacer()
                Text(adapter.blacklistedAssetIds.isEmpty ? "Empty" : "\(adapter.blacklistedAssetIds.count) asset\(adapter.blacklistedAssetIds.count == 1 ? "" : "s")")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text("Permanent, per account, keyed by asset — a re-rezzed copy of a blacklisted asset stays hidden. Saved to \(account.map { "this account's file" } ?? "the account's file") after every change; the session never clears it on login.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if adapter.blacklistedAssetIds.isEmpty {
                Text("Nothing blacklisted. Blacklist an asset from a search result above.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                List(adapter.blacklistedAssetIds, id: \.self) { assetId in
                    HStack {
                        Text(assetId)
                            .font(.callout)
                            .textSelection(.enabled)
                        Spacer()
                        Button("Remove") { adapter.unblacklistAsset(assetId) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Remove this asset from the blacklist — objects made of it become visible again, unless derendered this session.")
                    }
                }
                .listStyle(.plain)
                .frame(minHeight: 80)
            }
        }
    }
}

/// A short form of an asset UUID for menu items: the first 8
/// hex characters. The full UUID is what the blacklist stores
/// — the menu shows the short form only because the core
/// carries no name or type for an arbitrary asset.
func macAreaSearchShortId(_ uuid: String) -> String {
    String(uuid.prefix(8))
}
