// Swift 5.9+ | iOS 17.0+ | Sources/Models/Models.swift | Pure Foundation

import Foundation

/// Supported collateral asset categories in the pawnshop.
enum AssetCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case laptop = "Laptop"
    case phone = "Điện thoại"
    case vehicle = "Xe"

    var id: String { rawValue }
    var displayName: String { rawValue }
    var requiresPlate: Bool { self == .vehicle }
    var defaultPeriodDays: Int { self == .vehicle ? 30 : 15 }
    var defaultRatePercent: Double { 4.0 }

    static func from(_ raw: String) -> AssetCategory {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch lower {
        case "laptop":
            return .laptop
        case "điện thoại", "dien thoai", "phone", "smartphone":
            return .phone
        default:
            return .vehicle
        }
    }
}

/// Lifecycle status of a pawn contract.
enum ContractStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case active = "active"
    case redeemed = "redeemed"
    case cancelled = "cancelled"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .active: return "Đang cầm"
        case .redeemed: return "Đã chuộc"
        case .cancelled: return "Đã hủy"
        }
    }
}

/// Computed due status for display & filtering.
enum DueStatus: String, Codable, CaseIterable, Sendable {
    case onTime = "Còn hạn"
    case dueSoon = "Sắp đến hạn"
    case overdue = "Quá hạn"
    case redeemed = "Đã chuộc"
    case cancelled = "Đã hủy"
}

/// App appearance preference.
enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "Hệ thống"
        case .light: return "Sáng"
        case .dark: return "Tối"
        }
    }
}

/// Persisted application settings.
struct AppSettings: Codable, Equatable, Sendable {
    var shopName: String = "TIỆM CẦM ĐỒ"
    var shopPhone: String = ""
    var shopAddress: String = ""
    var roundUnit: Int = 1000
    var dueSoonDays: Int = 3
    var minOneDay: Bool = true
    var appearance: String = "system" // "system" | "light" | "dark"

    var appearanceMode: AppAppearance {
        get { AppAppearance(rawValue: appearance) ?? .system }
        set { appearance = newValue.rawValue }
    }
}

/// Payment transaction type.
enum PaymentType: String, Codable, Sendable {
    case interest = "interest"
    case redeem = "redeem"

    var displayName: String {
        switch self {
        case .interest: return "Đóng lãi"
        case .redeem: return "Chuộc đồ"
        }
    }
}

/// Individual payment record attached to a contract.
struct PaymentRecord: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var contractId: UUID
    var paymentType: PaymentType
    var amount: Int
    var periodsCount: Int
    var paidFromDate: Date
    var paidUntilDate: Date
    var paymentDate: Date
    var note: String

    init(
        id: UUID = UUID(),
        contractId: UUID,
        paymentType: PaymentType,
        amount: Int,
        periodsCount: Int = 0,
        paidFromDate: Date,
        paidUntilDate: Date,
        paymentDate: Date = Date(),
        note: String = ""
    ) {
        self.id = id
        self.contractId = contractId
        self.paymentType = paymentType
        self.amount = amount
        self.periodsCount = periodsCount
        self.paidFromDate = paidFromDate
        self.paidUntilDate = paidUntilDate
        self.paymentDate = paymentDate
        self.note = note
    }
}

/// Core pawn contract entity.
struct Contract: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var stt: Int
    var ticketCode: String
    var customerName: String
    var phone: String
    var cccdNumber: String
    var itemName: String
    var itemCategory: AssetCategory
    var licensePlate: String
    var collateralValue: Int
    var principal: Int
    var pawnDate: Date
    var conditionNote: String
    var periodDays: Int
    var ratePercent: Double
    var interestPaidUntil: Date?
    var totalInterestPaid: Int
    var cccdFrontPath: String
    var cccdBackPath: String
    var cccdFrontSha256: String
    var cccdBackSha256: String
    var status: ContractStatus
    var redeemedDate: Date?
    var redeemedAmount: Int?
    var cancelReason: String?
    var cancelledDate: Date?
    var payments: [PaymentRecord]
    var createdAt: Date
    var updatedAt: Date
}

/// Blacklisted customer record.
struct BlacklistEntry: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var name: String
    var cccdNumber: String
    var phone: String
    var reason: String
    var addedAt: Date
    var addedBy: String

    init(
        id: UUID = UUID(),
        name: String,
        cccdNumber: String,
        phone: String,
        reason: String,
        addedAt: Date = Date(),
        addedBy: String = "nhân viên"
    ) {
        self.id = id
        self.name = name
        self.cccdNumber = cccdNumber
        self.phone = phone
        self.reason = reason
        self.addedAt = addedAt
        self.addedBy = addedBy
    }
}

/// Single interest period breakdown row.
struct InterestRow: Identifiable, Equatable, Sendable {
    var id: Int { periodIndex }
    let periodIndex: Int
    let startDate: Date
    let endDate: Date
    let daysInPeriod: Int
    let periodDays: Int
    let basePrincipal: Int
    let effectiveRatePercent: Double
    let interestAmount: Int
    let status: String      // "Đã đóng" | "Chưa đóng" | "Đang tính" | "Dự kiến đóng"
    let feeType: String     // "tiered" | "flat"
}

/// Full interest calculation result for a contract at a given target date.
struct InterestCalculation: Equatable, Sendable {
    let principal: Int
    let effectivePrincipal: Int
    let category: AssetCategory
    let collateralValue: Int
    let periodDays: Int
    let ratePercent: Double
    let startDate: Date
    let targetDate: Date
    let elapsedDays: Int
    let billedDays: Int
    let effectiveRatePercent: Double
    let unpaidInterest: Int
    let totalRedeemAmount: Int
    let periods: [InterestRow]
    let currentPeriodDueDate: Date
    let daysUntilDue: Int
    let dueStatus: DueStatus
    let isLowVehicle: Bool
}

/// Preview/result of paying 1 or more extension periods.
struct PayPeriodsResult: Equatable, Sendable {
    let interestAmount: Int
    let daysCovered: Int
    let newPaidUntilDate: Date
    let periods: [InterestRow]
}

/// KPI summary across all contracts.
struct DashboardStats: Equatable, Sendable {
    let totalActiveCount: Int
    let dueSoonCount: Int
    let overdueCount: Int
    let redeemedCount: Int
    let cancelledCount: Int
    let activePrincipalSum: Int
    let totalInterestCollected: Int
}

/// Result of SHA-256 chain + CCCD file integrity verification.
struct IntegrityReport: Equatable, Sendable {
    let isValid: Bool
    let totalEntries: Int
    let message: String
    let filesChecked: Int
    let issues: [String]
}

/// Domain validation & persistence errors with localized Vietnamese descriptions.
enum PawnError: LocalizedError, Equatable {
    case validation(String)
    case notFound(String)
    case invalidState(String)
    case storage(String)

    var errorDescription: String? {
        switch self {
        case .validation(let msg),
             .notFound(let msg),
             .invalidState(let msg),
             .storage(let msg):
            return msg
        }
    }
}
