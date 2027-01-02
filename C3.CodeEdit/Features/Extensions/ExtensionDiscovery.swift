//
//  ExtensionDiscovery.swift
//  CodeEdit
//
//  Created by Wouter Hennen on 31/12/2022.
//

import Foundation
import ExtensionFoundation
import CollectionConcurrencyKit

/// Discovery of available extension endpoints.
final class ExtensionDiscovery: ObservableObject {
    /// Shared instance of this class.
    static var shared = ExtensionDiscovery()

    /// Endpoint used by extensions.
    static var endPointIdentifier = "net.c0d3d.C3CodeEdit.extension"

    /// Publishes a list of extension endpoints approved by the user.
    /// These endpoints can be used to create new extension processes with XPC.
    @Published var extensions: [ExtensionInfo] = []

    private var discoverTask: Task<Void, Never>?
    private var availabilityTask: Task<Void, Never>?

    // Init is private as only 1 instance of this class may (needs to) exist.
    private init() {
        // Two separate tasks need to be used, as the awaits never finish.
        discoverTask = discover()
        availabilityTask = availabilityOverview()
    }

    /// Discover all the extensions approved by the user. Updates `extensions` when an extension gets enabled/disabled.
    /// Warning: This function will continue to run and won't return. Therefore, it should be ran in a separate `Task`.
    private func discover() -> Task<Void, Never> {
        Task { [weak self] in
            do {
                let sequence = try AppExtensionIdentity.matching(appExtensionPointIDs: Self.endPointIdentifier)

                for await endpoints in sequence {
                    guard !Task.isCancelled && self != nil else { return }
                    await self?.updateExtensions(endpoints: endpoints, shouldRestartExisting: true)
                }
            } catch {
                print("Error while searching for extensions: \(error.localizedDescription)")
            }
        }
    }

    private func updateExtensions(endpoints: [AppExtensionIdentity], shouldRestartExisting: Bool = false) async {
        let extensions = await endpoints.concurrentCompactMap {
            try? await ExtensionInfo(endpoint: $0)
        }

        await MainActor.run {
            self.extensions = extensions
        }

        if shouldRestartExisting {
            self.extensions.filter(\.isDebug)
                .forEach {
                    print("Restarting \($0.name)...")
                    $0.restart()
                }
        }
    }

    /// Observes extensions available on the system, and reports if extensions are disabled.
    /// These extensions must be enabled by the user first, before they can be discovered by `discover`.
    /// Warning: This function will continue to run and won't return. Therefore, it should be ran in a separate `Task`.
    private func availabilityOverview() -> Task<Void, Never> {
        Task { [weak self] in
            for await availability in AppExtensionIdentity.availabilityUpdates {
                guard !Task.isCancelled && self != nil else { return }
                do {
                    if availability.disabledCount > 0 {
                        print("Found \(availability.disabledCount) disabled extensions awaiting user approval.")
                    }

                    if availability.unapprovedCount > 0 {
                        print("Found \(availability.unapprovedCount) unapproved extensions awaiting user approval.")
                    }

                    let sequence = try AppExtensionIdentity.matching(appExtensionPointIDs: Self.endPointIdentifier)

                    let extensions = await sequence.first { _ in true }

                    guard let extensions else { return }
                    await self?.updateExtensions(endpoints: extensions)
                } catch {
                    print("Could not refresh available extensions: \(error.localizedDescription)")
                }
            }
        }
    }
}
