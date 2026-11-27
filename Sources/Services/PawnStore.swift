// Swift 5.9+ | iOS 17.0+ | Sources/Services/PawnStore.swift | Foundation + CryptoKit + UIKit + ImageIO

import CryptoKit
import Foundation
import ImageIO
import Observation
import UIKit

/// Main observable state store backed by atomic JSON + resized CCCD JPEGs + SHA-256 audit chain.
@MainActor
@Observable
final class PawnStore {
    private struct PersistedState: Codable {
        var contracts: [Contract]
        var blacklist: [BlacklistEntry]
        var settings: AppSettings
    }

    private(set) var contracts: [Contract] = []
    private(set) var blacklist: [BlacklistEntry] = []
    private(set) var settings: AppSettings = AppSettings()

    let baseDirectory: URL
    let cccdDirectory: URL
    let logsDirectory: URL
    let stateFileURL: URL
    let auditLogger: AuditLogger

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(baseDirectory: URL? = nil) {
        let root: URL
        if let customDir = baseDirectory {
            root = customDir
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            root = appSupport.appendingPathComponent("QuanLyCamDo", isDirectory: true)
        }

        self.baseDirectory = root
        self.cccdDirectory = root.appendingPathComponent("cccd", isDirectory: true)
        self.logsDirectory = root.appendingPathComponent(".logs", isDirectory: true)
        self.stateFileURL = root.appendingPathComponent("pawnshop_state.json", isDirectory: false)
        self.auditLogger = AuditLogger(logsDirectory: self.logsDirectory)

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        ensureDirectories()
        loadState()
    }

    // MARK: - Persistence

    private func ensureDirectories() {
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: cccdDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
    }

    private func loadState() {
        guard fileManager.fileExists(atPath: stateFileURL.path),
              let data = try? Data(contentsOf: stateFileURL),
              let state = try? decoder.decode(PersistedState.self, from: data) else {
            return
        }
        self.contracts = state.contracts
        self.blacklist = state.blacklist
        self.settings = state.settings
    }

    private func saveState() throws {
        ensureDirectories()
        let state = PersistedState(
            contracts: contracts,
            blacklist: blacklist,
            settings: settings
        )
        let data = try encoder.encode(state)
        try data.write(to: stateFileURL, options: [.atomic])
    }

    // MARK: - Contract CRUD & Actions

    @discardableResult
    func createContract(
        customerName: String,
        phone: String,
        cccdNumber: String,
        itemName: String,
        itemCategory: AssetCategory,
        licensePlate: String,
        collateralValue: Int = 0,
        principal: Int,
        pawnDate: Date = Date(),
        conditionNote: String = "",
        periodDays: Int? = nil,
        ratePercent: Double? = nil,
        frontImageData: Data,
        backImageData: Data
    ) throws -> Contract {
        let cleanName = customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCCCD = cccdNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanItem = itemName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPlate = itemCategory.requiresPlate ? licensePlate.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let cleanCondition = conditionNote.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanName.isEmpty else { throw PawnError.validation("Tên khách hàng là bắt buộc.") }
        guard !cleanItem.isEmpty else { throw PawnError.validation("Tên món đồ là bắt buộc.") }
        guard !cleanPhone.isEmpty else { throw PawnError.validation("Số điện thoại là bắt buộc.") }
        guard !cleanCCCD.isEmpty else { throw PawnError.validation("Số CCCD là bắt buộc.") }
        if itemCategory.requiresPlate && cleanPlate.isEmpty {
            throw PawnError.validation("Loại tài sản 'Xe' bắt buộc phải nhập Biển số xe.")
        }
        guard principal > 0 else { throw PawnError.validation("Số tiền cầm phải lớn hơn 0.") }
        guard collateralValue >= 0 else { throw PawnError.validation("Giá trị tài sản không được âm.") }

        let resolvedPeriod = periodDays ?? itemCategory.defaultPeriodDays
        guard (1...3650).contains(resolvedPeriod) else {
            throw PawnError.validation("Số ngày mỗi kỳ phải từ 1 đến 3650.")
        }
        let resolvedRate = ratePercent ?? itemCategory.defaultRatePercent
        guard (0.0...1000.0).contains(resolvedRate) else {
            throw PawnError.validation("Lãi suất % không hợp lệ.")
        }

        let nextStt = (contracts.map(\.stt).max() ?? 0) + 1
        let ticketCode = String(format: "CD-%04d", nextStt)

        let frontSaved = try saveCCCDImageData(frontImageData, ticketCode: ticketCode, side: "front", version: 1)
        let backSaved = try saveCCCDImageData(backImageData, ticketCode: ticketCode, side: "back", version: 1)

        let now = Date()
        let contract = Contract(
            id: UUID(),
            stt: nextStt,
            ticketCode: ticketCode,
            customerName: cleanName,
            phone: cleanPhone,
            cccdNumber: cleanCCCD,
            itemName: cleanItem,
            itemCategory: itemCategory,
            licensePlate: cleanPlate,
            collateralValue: collateralValue,
            principal: principal,
            pawnDate: pawnDate,
            conditionNote: cleanCondition,
            periodDays: resolvedPeriod,
            ratePercent: resolvedRate,
            interestPaidUntil: nil,
            totalInterestPaid: 0,
            cccdFrontPath: frontSaved.relativePath,
            cccdBackPath: backSaved.relativePath,
            cccdFrontSha256: frontSaved.sha256,
            cccdBackSha256: backSaved.sha256,
            status: .active,
            redeemedDate: nil,
            redeemedAmount: nil,
            cancelReason: nil,
            cancelledDate: nil,
            payments: [],
            createdAt: now,
            updatedAt: now
        )

        contracts.insert(contract, at: 0)
        try saveState()

        try auditLogger.log(
            action: "CREATE_CONTRACT",
            ticketCode: ticketCode,
            summary: "Khách: \(cleanName) | Món đồ: \(cleanItem) | Gốc: \(principal) đ",
            evidenceSha256: frontSaved.sha256
        )

        return contract
    }

    @discardableResult
    func payInterest(
        contractId: UUID,
        numPeriods: Int = 1,
        payDate: Date = Date(),
        note: String = ""
    ) throws -> Contract {
        guard let index = contracts.firstIndex(where: { $0.id == contractId }) else {
            throw PawnError.notFound("Không tìm thấy hợp đồng.")
        }
        var contract = contracts[index]
        guard contract.status == .active else {
            throw PawnError.invalidState("Hợp đồng \(contract.ticketCode) không ở trạng thái đang cầm.")
        }

        let payResult = try InterestCalculator.calculatePayPeriods(
            principal: contract.principal,
            category: contract.itemCategory,
            pawnDate: contract.pawnDate,
            paidUntilDate: contract.interestPaidUntil,
            numPeriods: numPeriods,
            collateralValue: contract.collateralValue,
            periodDays: contract.periodDays,
            roundUnit: settings.roundUnit
        )

        let paidFrom = contract.interestPaidUntil ?? contract.pawnDate
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let payment = PaymentRecord(
            contractId: contract.id,
            paymentType: .interest,
            amount: payResult.interestAmount,
            periodsCount: numPeriods,
            paidFromDate: paidFrom,
            paidUntilDate: payResult.newPaidUntilDate,
            paymentDate: payDate,
            note: cleanNote
        )

        contract.interestPaidUntil = payResult.newPaidUntilDate
        contract.totalInterestPaid += payResult.interestAmount
        contract.payments.append(payment)
        contract.updatedAt = Date()

        contracts[index] = contract
        try saveState()

        try auditLogger.log(
            action: "PAY_INTEREST",
            ticketCode: contract.ticketCode,
            summary: "Đóng \(numPeriods) kỳ: \(payResult.interestAmount) đ"
        )

        return contract
    }

    @discardableResult
    func redeemContract(
        contractId: UUID,
        redeemDate: Date = Date(),
        note: String = ""
    ) throws -> Contract {
        guard let index = contracts.firstIndex(where: { $0.id == contractId }) else {
            throw PawnError.notFound("Không tìm thấy hợp đồng.")
        }
        var contract = contracts[index]
        guard contract.status == .active else {
            throw PawnError.invalidState("Hợp đồng \(contract.ticketCode) không ở trạng thái đang cầm.")
        }

        let calc = InterestCalculator.calculateContractInterest(
            principal: contract.principal,
            category: contract.itemCategory,
            pawnDate: contract.pawnDate,
            targetDate: redeemDate,
            paidUntilDate: contract.interestPaidUntil,
            collateralValue: contract.collateralValue,
            periodDays: contract.periodDays,
            minOneDay: settings.minOneDay,
            roundUnit: settings.roundUnit,
            dueSoonDays: settings.dueSoonDays
        )

        let paidFrom = contract.interestPaidUntil ?? contract.pawnDate
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let payment = PaymentRecord(
            contractId: contract.id,
            paymentType: .redeem,
            amount: calc.totalRedeemAmount,
            periodsCount: 0,
            paidFromDate: paidFrom,
            paidUntilDate: redeemDate,
            paymentDate: redeemDate,
            note: cleanNote
        )

        contract.status = .redeemed
        contract.redeemedDate = redeemDate
        contract.redeemedAmount = calc.totalRedeemAmount
        contract.totalInterestPaid += calc.unpaidInterest
        contract.payments.append(payment)
        contract.updatedAt = Date()

        contracts[index] = contract
        try saveState()

        try auditLogger.log(
            action: "REDEEM_CONTRACT",
            ticketCode: contract.ticketCode,
            summary: "Tất toán chuộc đồ: \(calc.totalRedeemAmount) đ (Lãi: \(calc.unpaidInterest) đ)"
        )

        return contract
    }

    @discardableResult
    func updateContract(
        contractId: UUID,
        customerName: String,
        phone: String,
        cccdNumber: String,
        itemName: String,
        itemCategory: AssetCategory,
        licensePlate: String,
        collateralValue: Int,
        principal: Int,
        pawnDate: Date,
        conditionNote: String,
        periodDays: Int,
        ratePercent: Double,
        reason: String,
        frontImageData: Data? = nil,
        backImageData: Data? = nil
    ) throws -> Contract {
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else {
            throw PawnError.validation("Bắt buộc phải nhập lý do chỉnh sửa hợp đồng.")
        }

        guard let index = contracts.firstIndex(where: { $0.id == contractId }) else {
            throw PawnError.notFound("Không tìm thấy hợp đồng.")
        }
        var contract = contracts[index]
        guard contract.status != .cancelled else {
            throw PawnError.invalidState("Không thể chỉnh sửa phiếu đã hủy (\(contract.ticketCode)).")
        }

        let cleanName = customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCCCD = cccdNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanItem = itemName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPlate = itemCategory.requiresPlate ? licensePlate.trimmingCharacters(in: .whitespacesAndNewlines) : ""

        guard !cleanName.isEmpty else { throw PawnError.validation("Tên khách hàng không được để trống.") }
        guard !cleanItem.isEmpty else { throw PawnError.validation("Tên món đồ không được để trống.") }
        guard !cleanPhone.isEmpty else { throw PawnError.validation("Số điện thoại không được để trống.") }
        guard !cleanCCCD.isEmpty else { throw PawnError.validation("Số CCCD không được để trống.") }
        if itemCategory.requiresPlate && cleanPlate.isEmpty {
            throw PawnError.validation("Loại tài sản 'Xe' bắt buộc phải nhập Biển số xe.")
        }
        guard principal > 0 else { throw PawnError.validation("Số tiền cầm phải lớn hơn 0.") }
        guard collateralValue >= 0 else { throw PawnError.validation("Giá trị tài sản không được âm.") }
        guard (1...3650).contains(periodDays) else {
            throw PawnError.validation("Số ngày mỗi kỳ phải từ 1 đến 3650.")
        }
        guard (0.0...1000.0).contains(ratePercent) else {
            throw PawnError.validation("Lãi suất % không hợp lệ.")
        }

        if let frontData = frontImageData {
            let version = nextCCCDVersion(ticketCode: contract.ticketCode, side: "front")
            let saved = try saveCCCDImageData(frontData, ticketCode: contract.ticketCode, side: "front", version: version)
            contract.cccdFrontPath = saved.relativePath
            contract.cccdFrontSha256 = saved.sha256
        }

        if let backData = backImageData {
            let version = nextCCCDVersion(ticketCode: contract.ticketCode, side: "back")
            let saved = try saveCCCDImageData(backData, ticketCode: contract.ticketCode, side: "back", version: version)
            contract.cccdBackPath = saved.relativePath
            contract.cccdBackSha256 = saved.sha256
        }

        contract.customerName = cleanName
        contract.phone = cleanPhone
        contract.cccdNumber = cleanCCCD
        contract.itemName = cleanItem
        contract.itemCategory = itemCategory
        contract.licensePlate = cleanPlate
        contract.collateralValue = collateralValue
        contract.principal = principal
        contract.pawnDate = pawnDate
        contract.conditionNote = conditionNote.trimmingCharacters(in: .whitespacesAndNewlines)
        contract.periodDays = periodDays
        contract.ratePercent = ratePercent
        contract.updatedAt = Date()

        contracts[index] = contract
        try saveState()

        try auditLogger.log(
            action: "UPDATE_CONTRACT",
            ticketCode: contract.ticketCode,
            summary: "Lý do: \(cleanReason)"
        )

        return contract
    }

    @discardableResult
    func cancelContract(contractId: UUID, reason: String) throws -> Contract {
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else {
            throw PawnError.validation("Bắt buộc phải nhập lý do hủy phiếu.")
        }

        guard let index = contracts.firstIndex(where: { $0.id == contractId }) else {
            throw PawnError.notFound("Không tìm thấy hợp đồng.")
        }
        var contract = contracts[index]
        guard contract.status == .active else {
            throw PawnError.invalidState("Chỉ có thể hủy phiếu đang cầm (\(contract.ticketCode)).")
        }

        let now = Date()
        contract.status = .cancelled
        contract.cancelReason = cleanReason
        contract.cancelledDate = now
        contract.updatedAt = now

        contracts[index] = contract
        try saveState()

        try auditLogger.log(
            action: "CANCEL_CONTRACT",
            ticketCode: contract.ticketCode,
            summary: "Hủy phiếu — Lý do: \(cleanReason)"
        )

        return contract
    }

    // MARK: - Blacklist

    @discardableResult
    func addBlacklist(
        name: String,
        cccdNumber: String,
        phone: String,
        reason: String,
        addedBy: String = "nhân viên"
    ) throws -> BlacklistEntry {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCCCD = cccdNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanName.isEmpty || !cleanCCCD.isEmpty || !cleanPhone.isEmpty else {
            throw PawnError.validation("Phải nhập ít nhất Tên khách hàng, Số CCCD hoặc Số điện thoại.")
        }

        let entry = BlacklistEntry(
            name: cleanName,
            cccdNumber: cleanCCCD,
            phone: cleanPhone,
            reason: cleanReason,
            addedAt: Date(),
            addedBy: addedBy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "nhân viên" : addedBy
        )

        blacklist.insert(entry, at: 0)
        try saveState()

        try auditLogger.log(
            action: "ADD_BLACKLIST",
            ticketCode: "BLACKLIST",
            summary: "Khách: \(cleanName) | CCCD: \(cleanCCCD) | SĐT: \(cleanPhone) | Lý do: \(cleanReason)"
        )

        return entry
    }

    func removeBlacklist(id: UUID) throws {
        guard let index = blacklist.firstIndex(where: { $0.id == id }) else {
            throw PawnError.notFound("Không tìm thấy mục danh sách đen.")
        }
        let removed = blacklist.remove(at: index)
        try saveState()

        try auditLogger.log(
            action: "REMOVE_BLACKLIST",
            ticketCode: "BLACKLIST",
            summary: "Xóa khỏi danh sách đen: \(removed.name) (\(removed.cccdNumber))"
        )
    }

    func checkBlacklist(name: String = "", cccdNumber: String = "", phone: String = "") -> [BlacklistEntry] {
        let n = Self.normalizeSearchText(name.trimmingCharacters(in: .whitespacesAndNewlines))
        let c = cccdNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = phone.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !n.isEmpty || !c.isEmpty || !p.isEmpty else { return [] }

        return blacklist.filter { entry in
            let cccdMatch = !c.isEmpty && !entry.cccdNumber.isEmpty && entry.cccdNumber == c
            let phoneMatch = !p.isEmpty && !entry.phone.isEmpty && entry.phone == p
            let nameMatch = !n.isEmpty && !entry.name.isEmpty && Self.normalizeSearchText(entry.name) == n
            return cccdMatch || phoneMatch || nameMatch
        }
    }

    func searchBlacklist(_ query: String) -> [BlacklistEntry] {
        let q = Self.normalizeSearchText(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return blacklist }
        return blacklist.filter { entry in
            let haystack = "\(entry.name) \(entry.cccdNumber) \(entry.phone) \(entry.reason)"
            return Self.normalizeSearchText(haystack).contains(q)
        }
    }

    // MARK: - Settings

    func updateSettings(_ newSettings: AppSettings) throws {
        guard newSettings.roundUnit >= 1 else {
            throw PawnError.validation("Đơn vị làm tròn phải >= 1.")
        }
        guard newSettings.dueSoonDays >= 0 else {
            throw PawnError.validation("Số ngày cảnh báo sắp đến hạn không được âm.")
        }

        let validAppearance = ["system", "light", "dark"].contains(newSettings.appearance)
            ? newSettings.appearance
            : "system"

        var sanitized = newSettings
        sanitized.shopName = newSettings.shopName.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized.shopPhone = newSettings.shopPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized.shopAddress = newSettings.shopAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized.appearance = validAppearance

        let changed = (sanitized != settings)
        settings = sanitized
        try saveState()

        if changed {
            try auditLogger.log(
                action: "UPDATE_SETTINGS",
                ticketCode: "SYSTEM",
                summary: "Tiệm: \(sanitized.shopName) | Làm tròn: \(sanitized.roundUnit) đ | Sắp hạn: \(sanitized.dueSoonDays) ngày"
            )
        }
    }

    // MARK: - Integrity Verification

    func verifyIntegrity() -> IntegrityReport {
        let chain = auditLogger.verifyChain()
        if !chain.valid {
            return IntegrityReport(
                isValid: false,
                totalEntries: chain.totalEntries,
                message: chain.message,
                filesChecked: 0,
                issues: [chain.message]
            )
        }

        if !contracts.isEmpty && chain.totalEntries == 0 {
            let msg = "Cảnh báo: Đã có hợp đồng trong bộ nhớ nhưng log SHA-256 bị xóa trắng!"
            return IntegrityReport(
                isValid: false,
                totalEntries: 0,
                message: msg,
                filesChecked: 0,
                issues: ["audit_chain.jsonl"]
            )
        }

        var filesChecked = 0
        var issues: [String] = []

        for contract in contracts {
            for (relPath, expectedSha, label) in [
                (contract.cccdFrontPath, contract.cccdFrontSha256, "mặt trước"),
                (contract.cccdBackPath, contract.cccdBackSha256, "mặt sau"),
            ] {
                filesChecked += 1
                let url = baseDirectory.appendingPathComponent(relPath, isDirectory: false)
                guard fileManager.fileExists(atPath: url.path),
                      let data = try? Data(contentsOf: url) else {
                    issues.append("\(contract.ticketCode): thiếu ảnh CCCD \(label)")
                    continue
                }
                let actualSha = sha256Hex(data)
                if actualSha != expectedSha {
                    issues.append("\(contract.ticketCode): sai SHA-256 ảnh CCCD \(label)")
                }
            }
        }

        if !issues.isEmpty {
            return IntegrityReport(
                isValid: false,
                totalEntries: chain.totalEntries,
                message: "Phát hiện \(issues.count) tệp CCCD bị mất hoặc sai SHA-256: \(issues[0])",
                filesChecked: filesChecked,
                issues: issues
            )
        }

        return IntegrityReport(
            isValid: true,
            totalEntries: chain.totalEntries,
            message: "Toàn vẹn dữ liệu hợp lệ: \(chain.totalEntries) bản ghi log SHA-256 và \(filesChecked) ảnh CCCD khớp 100%.",
            filesChecked: filesChecked,
            issues: []
        )
    }

    // MARK: - Queries, KPIs & Interest Helpers

    func calculateInterest(for contract: Contract, targetDate: Date = Date()) -> InterestCalculation {
        let effectiveTarget: Date
        if contract.status == .redeemed, let rd = contract.redeemedDate {
            effectiveTarget = rd
        } else if contract.status == .cancelled, let cd = contract.cancelledDate {
            effectiveTarget = cd
        } else {
            effectiveTarget = targetDate
        }

        return InterestCalculator.calculateContractInterest(
            principal: contract.principal,
            category: contract.itemCategory,
            pawnDate: contract.pawnDate,
            targetDate: effectiveTarget,
            paidUntilDate: contract.interestPaidUntil,
            collateralValue: contract.collateralValue,
            periodDays: contract.periodDays,
            minOneDay: settings.minOneDay,
            roundUnit: settings.roundUnit,
            dueSoonDays: settings.dueSoonDays
        )
    }

    func previewInterest(
        principal: Int,
        category: AssetCategory,
        pawnDate: Date,
        targetDate: Date = Date(),
        paidUntilDate: Date? = nil,
        collateralValue: Int = 0
    ) -> InterestCalculation {
        InterestCalculator.calculateContractInterest(
            principal: principal,
            category: category,
            pawnDate: pawnDate,
            targetDate: targetDate,
            paidUntilDate: paidUntilDate,
            collateralValue: collateralValue,
            periodDays: nil,
            minOneDay: settings.minOneDay,
            roundUnit: settings.roundUnit,
            dueSoonDays: settings.dueSoonDays
        )
    }

    func previewPayPeriods(for contract: Contract, numPeriods: Int) throws -> PayPeriodsResult {
        try InterestCalculator.calculatePayPeriods(
            principal: contract.principal,
            category: contract.itemCategory,
            pawnDate: contract.pawnDate,
            paidUntilDate: contract.interestPaidUntil,
            numPeriods: numPeriods,
            collateralValue: contract.collateralValue,
            periodDays: contract.periodDays,
            roundUnit: settings.roundUnit
        )
    }

    func dueStatus(for contract: Contract, targetDate: Date = Date()) -> DueStatus {
        switch contract.status {
        case .active:
            return calculateInterest(for: contract, targetDate: targetDate).dueStatus
        case .redeemed:
            return .redeemed
        case .cancelled:
            return .cancelled
        }
    }

    func filteredContracts(
        search: String = "",
        statusFilter: String = "all",
        categoryFilter: AssetCategory? = nil,
        targetDate: Date = Date()
    ) -> [Contract] {
        var result = contracts.sorted { $0.stt > $1.stt }

        if let cat = categoryFilter {
            result = result.filter { $0.itemCategory == cat }
        }

        let st = statusFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !st.isEmpty && st != "all" && st != "tất cả" {
            switch st {
            case "active", "đang cầm":
                result = result.filter { $0.status == .active }
            case "on_time", "còn hạn":
                result = result.filter { $0.status == .active && dueStatus(for: $0, targetDate: targetDate) == .onTime }
            case "due_soon", "sắp đến hạn":
                result = result.filter { $0.status == .active && dueStatus(for: $0, targetDate: targetDate) == .dueSoon }
            case "overdue", "quá hạn":
                result = result.filter { $0.status == .active && dueStatus(for: $0, targetDate: targetDate) == .overdue }
            case "redeemed", "đã chuộc":
                result = result.filter { $0.status == .redeemed }
            case "cancelled", "canceled", "đã hủy":
                result = result.filter { $0.status == .cancelled }
            default:
                break
            }
        }

        let q = Self.normalizeSearchText(search.trimmingCharacters(in: .whitespacesAndNewlines))
        if !q.isEmpty {
            result = result.filter { item in
                let haystack = "\(item.stt) #\(item.stt) \(item.ticketCode) \(item.customerName) \(item.phone) \(item.cccdNumber) \(item.itemName) \(item.licensePlate)"
                return Self.normalizeSearchText(haystack).contains(q)
            }
        }

        return result
    }

    func dashboardStats(targetDate: Date = Date()) -> DashboardStats {
        var totalActive = 0
        var dueSoon = 0
        var overdue = 0
        var redeemed = 0
        var cancelled = 0
        var activePrincipal = 0
        var totalInterest = 0

        for contract in contracts {
            if contract.status != .cancelled {
                totalInterest += contract.totalInterestPaid
            }

            switch contract.status {
            case .active:
                totalActive += 1
                activePrincipal += contract.principal
                let status = calculateInterest(for: contract, targetDate: targetDate).dueStatus
                if status == .dueSoon {
                    dueSoon += 1
                } else if status == .overdue {
                    overdue += 1
                }
            case .redeemed:
                redeemed += 1
            case .cancelled:
                cancelled += 1
            }
        }

        return DashboardStats(
            totalActiveCount: totalActive,
            dueSoonCount: dueSoon,
            overdueCount: overdue,
            redeemedCount: redeemed,
            cancelledCount: cancelled,
            activePrincipalSum: activePrincipal,
            totalInterestCollected: totalInterest
        )
    }

    func auditHistory(for ticketCode: String) -> [AuditEntry] {
        auditLogger.getTicketHistory(ticketCode: ticketCode)
    }

    // MARK: - Search Normalization

    static func normalizeSearchText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    // MARK: - CCCD Image Helpers (Memory-Safe ImageIO Resize)

    func loadCCCDImage(relativePath: String) -> UIImage? {
        guard !relativePath.isEmpty else { return nil }
        let url = baseDirectory.appendingPathComponent(relativePath, isDirectory: false)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    func saveCCCDImageData(
        _ rawData: Data,
        ticketCode: String,
        side: String,
        version: Int = 1
    ) throws -> (relativePath: String, sha256: String) {
        let jpegData = try resizeAndCompressCCCD(rawData, maxDimension: 1600, compressionQuality: 0.85)
        let ticketDir = cccdDirectory.appendingPathComponent(ticketCode, isDirectory: true)
        try fileManager.createDirectory(at: ticketDir, withIntermediateDirectories: true)

        let suffix = version <= 1 ? "" : "_v\(version)"
        let fileName = "cccd_\(side)\(suffix).jpg"
        let fileURL = ticketDir.appendingPathComponent(fileName, isDirectory: false)
        try jpegData.write(to: fileURL, options: [.atomic])

        let relPath = "cccd/\(ticketCode)/\(fileName)"
        let hash = sha256Hex(jpegData)
        return (relPath, hash)
    }

    private func resizeAndCompressCCCD(
        _ rawData: Data,
        maxDimension: CGFloat = 1600,
        compressionQuality: CGFloat = 0.85
    ) throws -> Data {
        guard !rawData.isEmpty else {
            throw PawnError.validation("Dữ liệu ảnh CCCD bị rỗng.")
        }

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithData(rawData as CFData, sourceOptions as CFDictionary) else {
            throw PawnError.validation("Tệp ảnh CCCD không hợp lệ hoặc bị hỏng.")
        }

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            throw PawnError.validation("Không thể xử lý kích thước ảnh CCCD.")
        }

        let uiImage = UIImage(cgImage: cgImage)
        guard let jpegData = uiImage.jpegData(compressionQuality: compressionQuality) else {
            throw PawnError.validation("Không thể nén ảnh CCCD sang JPEG.")
        }
        return jpegData
    }

    private func nextCCCDVersion(ticketCode: String, side: String) -> Int {
        let ticketDir = cccdDirectory.appendingPathComponent(ticketCode, isDirectory: true)
        let files = (try? fileManager.contentsOfDirectory(atPath: ticketDir.path)) ?? []
        let count = files.filter { $0.hasPrefix("cccd_\(side)") }.count
        return max(1, count + 1)
    }

    private func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
