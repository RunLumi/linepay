import Foundation
import Testing

@testable import LinePayTelemetry

@Suite("Metadata")
struct MetadataTests {
    @Test("collects only coarse, non-identifying facts, and the language without a region")
    func coarseFacts() {
        let metadata = TelemetryMetadata.current(
            info: ["CFBundleShortVersionString": "2.4.1"],
            locale: Locale(identifier: "pt_BR"),
            operatingSystem: OperatingSystemVersion(
                majorVersion: 18, minorVersion: 1, patchVersion: 3)
        )
        #expect(metadata.version == "2.4.1")
        #expect(metadata.os == "18.1")
        #expect(metadata.device == "phone")
        #expect(metadata.locale == "pt")
        #expect(metadata.sdkVersion == "swift-linepay-1.0.0")
    }

    @Test("no region, script or variant ever reaches the locale field")
    func languageOnly() {
        for identifier in ["en_US", "zh-Hans_CN", "de_CH@calendar=buddhist", "ar_SA", "fil_PH"] {
            let metadata = TelemetryMetadata.current(
                info: nil, locale: Locale(identifier: identifier))
            let value = metadata.locale ?? ""
            #expect(!value.contains("-") && !value.contains("_"), "\(identifier) -> \(value)")
            #expect(value.utf8.count <= 3)
        }
        #expect(TelemetryMetadata.languageIdentifier("en") == "en")
        #expect(TelemetryMetadata.languageIdentifier("en-US") == nil)
        #expect(TelemetryMetadata.languageIdentifier("EN") == nil)
        #expect(TelemetryMetadata.languageIdentifier("") == nil)
        #expect(TelemetryMetadata.languageIdentifier(nil) == nil)
    }

    @Test("values that would not validate are omitted rather than sent")
    func invalidValuesOmitted() {
        let metadata = TelemetryMetadata.current(
            info: ["CFBundleShortVersionString": "1.0 beta (3)"],
            locale: Locale(identifier: "en_US"),
            operatingSystem: OperatingSystemVersion(
                majorVersion: 26, minorVersion: 0, patchVersion: 0)
        )
        #expect(metadata.version == nil)
        #expect(metadata.os == "26.0")
        #expect(TelemetryMetadata.current(info: nil).version == nil)
    }
}
