// Swift 5.9+ | iOS 17.0+ | Sources/Services/AuditLogger.swift | Foundation + CryptoKit

import CryptoKit
import Foundation

/// Single tamper-evident audit entry stored in `audit_chain.jsonl`.
struct AuditEntry: Codable, Identifiable, Equatable, Sendable {
    var id: Int { seq }
    let seq: Int
    let timestamp: String
    let action: String
    let ticketCode: String
    let summary: String
    let evidenceSha256: String?
    let prevHash: String
    let entryHash: String
}

private struct AuditPayload: Codable {
    let seq: Int
    let timestamp: String
    let action: String
    let ticketCode: String
    let summary: String
    let evidenceSha256: String?
    let prevHash: String
}

/// Append-only SHA-256 hash-chained JSONL audit logger.
final class AuditLogger {
    static let genesisHash = String(repeating: "0", count: 64)

    let logsDirectory: URL
    let chainFileURL: URL

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let isoFormatter: ISO8601DateFormatter

    init(logsDirectory: URL) {
        self.logsDirectory = logsDirectory
        self.chainFileURL = logsDirectory.appendingPathComponent("audit_chain.jsonl", isDirectory: false)

        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        self.encoder = enc

        self.decoder = JSONDecoder()

        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        self.isoFormatter = fmt

        try? fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
    }

    @discardableResult
    func log(
        action: String,
        ticketCode: String,
        summary: String,
        evidenceSha256: String? = nil
    ) throws -> AuditEntry {
        try fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)

        let lines = try readRawLines()
        let seq: Int
        let prevHash: String

        if let lastLine = lines.last {
            guard !lastLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let lastData = lastLine.data(using: .utf8),
                  let lastEntry = try? decoder.decode(AuditEntry.self, from: lastData) else {
                throw PawnError.storage("Tệp audit_chain.jsonl bị hỏng hoặc chứa dòng trống.")
            }
            seq = lastEntry.seq + 1
            prevHash = lastEntry.entryHash
        } else {
            seq = 1
            prevHash = Self.genesisHash
        }

        let payload = AuditPayload(
            seq: seq,
            timestamp: isoFormatter.string(from: Date()),
            action: action,
            ticketCode: ticketCode,
            summary: summary,
            evidenceSha256: evidenceSha256,
            prevHash: prevHash
        )
        let entryHash = try computeHash(for: payload)

        let entry = AuditEntry(
            seq: payload.seq,
            timestamp: payload.timestamp,
            action: payload.action,
            ticketCode: payload.ticketCode,
            summary: payload.summary,
            evidenceSha256: payload.evidenceSha256,
            prevHash: payload.prevHash,
            entryHash: entryHash
        )

        let lineData = try encoder.encode(entry)
        guard var lineString = String(data: lineData, encoding: .utf8) else {
            throw PawnError.storage("Không thể mã hóa bản ghi audit.")
        }
        lineString.append("\n")
        let appendData = Data(lineString.utf8)

        if fileManager.fileExists(atPath: chainFileURL.path) {
            let handle = try FileHandle(forWritingTo: chainFileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: appendData)
        } else {
            try appendData.write(to: chainFileURL, options: [.atomic])
        }

        return entry
    }

    func verifyChain() -> (valid: Bool, totalEntries: Int, message: String) {
        guard fileManager.fileExists(atPath: chainFileURL.path) else {
            return (true, 0, "Chưa có bản ghi log nào (chuỗi SHA-256 hợp lệ).")
        }

        let rawText: String
        do {
            rawText = try String(contentsOf: chainFileURL, encoding: .utf8)
        } catch {
            return (false, 0, "Không thể đọc tệp log: \(error.localizedDescription)")
        }

        if rawText.isEmpty {
            return (true, 0, "Chưa có bản ghi log nào (chuỗi SHA-256 hợp lệ).")
        }

        var lines = rawText.components(separatedBy: "\n")
        if lines.last == "" {
            lines.removeLast()
        }

        var expectedSeq = 1
        var expectedPrevHash = Self.genesisHash

        for (index, rawLine) in lines.enumerated() {
            let lineNumber = index + 1
            if rawLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return (false, index, "Phát hiện dòng trống/xóa dữ liệu tại dòng #\(lineNumber).")
            }

            guard let lineData = rawLine.data(using: .utf8),
                  let entry = try? decoder.decode(AuditEntry.self, from: lineData) else {
                return (false, index, "Dữ liệu JSON bị hỏng/sửa trái phép tại dòng #\(lineNumber).")
            }

            if entry.seq != expectedSeq {
                return (false, index, "Sai thứ tự bản ghi tại dòng #\(lineNumber): mong đợi seq=\(expectedSeq), thực tế seq=\(entry.seq).")
            }

            if entry.prevHash != expectedPrevHash {
                return (false, index, "Đứt gãy liên kết prev_hash tại seq=\(expectedSeq) (dấu hiệu xóa/chèn bản ghi).")
            }

            let payload = AuditPayload(
                seq: entry.seq,
                timestamp: entry.timestamp,
                action: entry.action,
                ticketCode: entry.ticketCode,
                summary: entry.summary,
                evidenceSha256: entry.evidenceSha256,
                prevHash: entry.prevHash
            )

            guard let recomputed = try? computeHash(for: payload),
                  recomputed == entry.entryHash else {
                return (false, index, "Sai mã băm SHA-256 tại seq=\(expectedSeq) (dữ liệu đã bị chỉnh sửa trái phép).")
            }

            expectedSeq += 1
            expectedPrevHash = entry.entryHash
        }

        return (true, lines.count, "Chuỗi log SHA-256 nguyên vẹn (\(lines.count) bản ghi hợp lệ).")
    }

    func getAllEntries() -> [AuditEntry] {
        guard let lines = try? readRawLines() else { return [] }
        return lines.compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return nil }
            return try? decoder.decode(AuditEntry.self, from: data)
        }
    }

    func getTicketHistory(ticketCode: String) -> [AuditEntry] {
        let target = ticketCode.trimmingCharacters(in: .whitespacesAndNewlines)
        return getAllEntries().filter { $0.ticketCode == target }
    }

    // MARK: - Private

    private func readRawLines() throws -> [String] {
        guard fileManager.fileExists(atPath: chainFileURL.path) else { return [] }
        let text = try String(contentsOf: chainFileURL, encoding: .utf8)
        if text.isEmpty { return [] }
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" {
            lines.removeLast()
        }
        return lines
    }

    private func computeHash(for payload: AuditPayload) throws -> String {
        let data = try encoder.encode(payload)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
