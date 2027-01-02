//
//  SoftwareUpdater.swift
//  CodeEdit
//
//  Created by Austin Condiff on 9/19/22.
//

import Foundation
import Sparkle

class SoftwareUpdater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = SoftwareUpdater()

    /// Fork releases require an independent update feed and signing configuration.
    static let isAvailable = false

    private var updaterController: SPUStandardUpdaterController?
    private var updater: SPUUpdater?
    private var automaticallyChecksForUpdatesObservation: NSKeyValueObservation?
    private var lastUpdateCheckDateObservation: NSKeyValueObservation?
    private var appcastURL = URL(
        string: "https://github.com/c0d3d-net/C3.CodeEdit/releases/download/latest/appcast.xml"
    )!

    @Published var automaticallyChecksForUpdates = false {
        didSet {
            updater?.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        }
    }

    @Published var lastUpdateCheckDate: Date?

    @Published var includePrereleaseVersions = true {
        didSet {
            UserDefaults.standard.setValue(includePrereleaseVersions, forKey: "includePrereleaseVersions")
        }
    }

    private var feedURLTask: Task<(), Never>?

    private func setFeedURL() async {
        guard let url = URL(string: "https://api.github.com/repos/c0d3d-net/C3.CodeEdit/releases/latest") else {
            await MainActor.run {
                self.updater?.setFeedURL(nil)
            }
            return
        }
        let request = URLRequest(url: url)
        guard let data = try? await URLSession.shared.data(for: request),
              let result = try? JSONDecoder().decode(GHAPIResult.self, from: data.0),
              let nextURL = URL(
                string: "https://github.com/c0d3d-net/C3.CodeEdit/releases/download/\(result.tagName)/appcast.xml"
              ) else {
            await MainActor.run {
                self.updater?.setFeedURL(nil)
            }
            return
        }
        await MainActor.run {
            appcastURL = nextURL
            self.updater?.setFeedURL(appcastURL)
        }
    }

    override init() {
        super.init()
        guard Self.isAvailable else { return }

        let controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        updaterController = controller
        updater = controller.updater

        feedURLTask = Task {
            await setFeedURL()
        }

        automaticallyChecksForUpdatesObservation = updater?.observe(
            \.automaticallyChecksForUpdates,
            options: [.initial, .new, .old],
            changeHandler: { [unowned self] updater, change in
                guard change.newValue != change.oldValue else { return }
                self.automaticallyChecksForUpdates = updater.automaticallyChecksForUpdates
            }
        )

        lastUpdateCheckDateObservation = updater?.observe(
            \.lastUpdateCheckDate,
            options: [.initial, .new, .old],
            changeHandler: { [unowned self] updater, _ in
                self.lastUpdateCheckDate = updater.lastUpdateCheckDate
            }
        )

        includePrereleaseVersions = UserDefaults.standard.bool(forKey: "includePrereleaseVersions")
    }

    deinit {
        feedURLTask?.cancel()
    }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        // TODO: Uncomment when production build is released. 
        // if includePrereleaseVersions {
        return ["dev"]
        // }
        // return []
    }

    func checkForUpdates() {
        guard Self.isAvailable else { return }
        updater?.checkForUpdates()
    }

    private struct GHAPIResult: Codable {
        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
        }

        var tagName: String
    }
}
