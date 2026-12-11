import Foundation

/// Worker-recorded follow-up, separate from the immutable calculation and comparison verdict.
enum ResolutionStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case reviewing, shared, awaitingResponse, corrected, explained, unresolved
    var id: String { rawValue }
    var title: String {
        switch self {
        case .reviewing: String(localized: "Reviewing evidence")
        case .shared: String(localized: "Shared for review")
        case .awaitingResponse: String(localized: "Awaiting a response")
        case .corrected: String(localized: "Correction confirmed by me")
        case .explained: String(localized: "Explanation accepted by me")
        case .unresolved: String(localized: "Still unresolved")
        }
    }
}

struct ResolutionEvent: Codable, Hashable, Sendable, Identifiable {
    let id: UUID
    let periodID: UUID
    let paystubID: UUID
    let findingID: String?
    let status: ResolutionStatus
    let note: String
    let recordedEpochSeconds: Int64

    init(
        id: UUID = UUID(), periodID: UUID, paystubID: UUID, findingID: String? = nil,
        status: ResolutionStatus, note: String, recordedEpochSeconds: Int64
    ) {
        self.id = id
        self.periodID = periodID
        self.paystubID = paystubID
        self.findingID = findingID
        self.status = status
        self.note = note
        self.recordedEpochSeconds = recordedEpochSeconds
    }
}
