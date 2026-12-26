import Foundation
import Testing

@testable import FtopUI

/// Asking the system for the icon of an app inside a simulator registers that app with the
/// Mac's LaunchServices, so the list must not ask.
@MainActor
@Suite struct AppIconTests {
    /// A flat bundle, laid out as a simulator's apps are, at `folder` under a fresh directory.
    private func withApp(in folder: String, info: [String: Any], _ body: (String) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ftop-icons-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appending(path: folder).appending(path: "Example.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Info.plist"))
        try body(app.path)
    }

    @Test func appInSimulatorRuntimeIsNotLookedUp() throws {
        try withApp(in: "iOS 27.0.simruntime/Contents/Resources/RuntimeRoot/Applications", info: ["CFBundleName": "Example"]) {
            #expect(AppIcons.image(for: $0) == nil)
        }
    }

    @Test func appInstalledInSimulatorIsNotLookedUp() throws {
        try withApp(in: "Devices/1/data/Containers/Bundle/Application/2", info: ["DTPlatformName": "iphonesimulator"]) {
            #expect(AppIcons.image(for: $0) == nil)
        }
    }

    @Test func macAppKeepsItsIcon() {
        #expect(AppIcons.image(for: "/System/Applications/Calculator.app") != nil)
    }

    @Test func iPadAppOnTheMacKeepsItsIcon() throws {
        try withApp(in: "Wrapper", info: ["DTPlatformName": "iphoneos"]) {
            #expect(AppIcons.image(for: $0) != nil)
        }
    }
}
