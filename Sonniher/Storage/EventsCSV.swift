import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Every event of the given nights as a CSV file, for the share sheet.
struct EventsCSV: Transferable {
    let sessions: [SleepSession]
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { csv in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(csv.fileName)
            try csv.text().write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }

    static let header = [
        "night_start", "event_start", "label", "detected_label", "sound", "duration_seconds",
        "loudness_db_above_room", "confidence", "favorite", "clip_file",
    ]

    func text() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withInternetDateTime]

        var lines = [Self.header.joined(separator: ",")]
        for night in sessions.sorted(by: { $0.start < $1.start }) {
            for event in night.events.sorted(by: { $0.start < $1.start }) {
                let fields: [String] = [
                    formatter.string(from: night.start),
                    formatter.string(from: event.start),
                    event.category.rawValue,
                    event.detectedCategory.rawValue,
                    event.topLabel,
                    String(format: "%.1f", event.duration),
                    String(format: "%.0f", event.peakLevel),
                    String(format: "%.2f", event.confidence),
                    event.isFavorite ? "yes" : "no",
                    event.clipFileName ?? "",
                ]
                lines.append(fields.map(Self.escape).joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func escape(_ field: String) -> String {
        guard field.contains(",") || field.contains("\"") || field.contains("\n") else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
