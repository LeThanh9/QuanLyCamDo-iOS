// Swift 5.9+ | iOS 17.0+ | Sources/Services/InterestCalculator.swift | Pure Foundation

import Foundation

/// Single-mode tiered interest calculation engine and VND rounding rules.
enum InterestCalculator {
    static let laptopPhonePeriod = 15
    static let vehicleHighPeriod = 30
    static let vehicleLowThreshold = 11_000_000
    static let vehicleLowFee = 250_000
    static let vehicleLowPeriod = 15

    static let laptopPhoneTiers: [(min: Int, max: Int, rate: Double)] = [
        (1, 5, 2.0),
        (6, 10, 3.0),
        (11, 15, 4.0),
    ]

    static let vehicleHighTiers: [(min: Int, max: Int, rate: Double)] = [
        (1, 5, 1.5),
        (6, 10, 2.0),
        (11, 15, 2.5),
        (16, 20, 3.0),
        (21, 26, 3.5),
        (27, 30, 4.0),
    ]

    private static let halfUpHandler = NSDecimalNumberHandler(
        roundingMode: .plain,
        scale: 0,
        raiseOnExactness: false,
        raiseOnOverflow: false,
        raiseOnUnderflow: false,
        raiseOnDivideByZero: false
    )

    private static let calendar = Calendar.current

    // MARK: - Vehicle Threshold & Tiers

    static func isVehicleLow(principal: Int, collateralValue: Int = 0) -> Bool {
        if collateralValue > 0 {
            return collateralValue < vehicleLowThreshold
        }
        return principal < vehicleLowThreshold
    }

    static func getTierRateAndPeriod(
        category: AssetCategory,
        days: Int,
        principal: Int,
        collateralValue: Int = 0
    ) -> (ratePercent: Double, fixedFee: Int, isFlat: Bool, periodDays: Int) {
        let d = max(1, days)
        if category == .vehicle {
            if isVehicleLow(principal: principal, collateralValue: collateralValue) {
                return (0.0, vehicleLowFee, true, vehicleLowPeriod)
            }
            for tier in vehicleHighTiers where d >= tier.min && d <= tier.max {
                return (tier.rate, 0, false, vehicleHighPeriod)
            }
            return (vehicleHighTiers.last?.rate ?? 4.0, 0, false, vehicleHighPeriod)
        }

        for tier in laptopPhoneTiers where d >= tier.min && d <= tier.max {
            return (tier.rate, 0, false, laptopPhonePeriod)
        }
        return (laptopPhoneTiers.last?.rate ?? 4.0, 0, false, laptopPhonePeriod)
    }

    // MARK: - VND Rounding (ROUND_HALF_UP)

    static func roundVnd(_ amount: Decimal, unit: Int = 1000) -> Int {
        let decAmount = NSDecimalNumber(decimal: amount)
        guard decAmount != NSDecimalNumber.notANumber else { return 0 }

        if unit <= 1 {
            return decAmount.rounding(accordingToBehavior: halfUpHandler).intValue
        }

        let decUnit = NSDecimalNumber(value: unit)
        let units = decAmount
            .dividing(by: decUnit)
            .rounding(accordingToBehavior: halfUpHandler)
        return units.multiplying(by: decUnit).intValue
    }

    static func roundVnd(_ amount: Double, unit: Int = 1000) -> Int {
        guard amount.isFinite else { return 0 }
        return roundVnd(Decimal(amount), unit: unit)
    }

    // MARK: - Contract Interest Calculation

    static func calculateContractInterest(
        principal: Int,
        category: AssetCategory,
        pawnDate: Date,
        targetDate: Date = Date(),
        paidUntilDate: Date? = nil,
        collateralValue: Int = 0,
        periodDays: Int? = nil,
        minOneDay: Bool = true,
        roundUnit: Int = 1000,
        dueSoonDays: Int = 3
    ) -> InterestCalculation {
        let basePrincipal = max(0, principal)
        let collatVal = max(0, collateralValue)
        let lowVeh = (category == .vehicle && isVehicleLow(principal: basePrincipal, collateralValue: collatVal))

        let pDays: Int
        if let customPeriod = periodDays, customPeriod > 0, customPeriod <= 3650 {
            pDays = customPeriod
        } else {
            pDays = lowVeh ? vehicleLowPeriod : category.defaultPeriodDays
        }

        let pawnDay = calendar.startOfDay(for: pawnDate)
        let targetDay = calendar.startOfDay(for: targetDate)
        let paidDay = paidUntilDate.map { calendar.startOfDay(for: $0) }

        let hasPriorPaid = paidDay.map { $0 > pawnDay } ?? false
        let effectiveStart = (hasPriorPaid ? paidDay : nil) ?? pawnDay

        var periods: [InterestRow] = []
        var periodIdx = 1

        // 1. Past paid periods
        if hasPriorPaid, let paidEnd = paidDay {
            var cursor = pawnDay
            while cursor < paidEnd {
                let candidateNext = addDays(pDays, to: cursor)
                let nxt = min(candidateNext, paidEnd)
                let chunk = max(0, daysBetween(cursor, nxt))

                let amt: Int
                let effRate: Double
                let feeType: String
                if lowVeh {
                    amt = vehicleLowFee
                    effRate = basePrincipal > 0
                        ? ((Double(vehicleLowFee) / Double(basePrincipal) * 100.0) * 100.0).rounded() / 100.0
                        : 0.0
                    feeType = "flat"
                } else {
                    let tier = getTierRateAndPeriod(
                        category: category,
                        days: chunk,
                        principal: basePrincipal,
                        collateralValue: collatVal
                    )
                    effRate = tier.ratePercent
                    amt = roundVnd(
                        Decimal(basePrincipal) * Decimal(tier.ratePercent) / Decimal(100),
                        unit: roundUnit
                    )
                    feeType = "tiered"
                }

                periods.append(
                    InterestRow(
                        periodIndex: periodIdx,
                        startDate: cursor,
                        endDate: nxt,
                        daysInPeriod: chunk,
                        periodDays: pDays,
                        basePrincipal: basePrincipal,
                        effectiveRatePercent: effRate,
                        interestAmount: amt,
                        status: "Đã đóng",
                        feeType: feeType
                    )
                )
                periodIdx += 1
                cursor = nxt
            }
        }

        // 2. Elapsed & billed days
        let rawElapsed = daysBetween(effectiveStart, targetDay)
        let elapsedDays = max(0, rawElapsed)
        let billedDays: Int
        if rawElapsed == 0 && !hasPriorPaid && minOneDay {
            billedDays = 1
        } else {
            billedDays = elapsedDays
        }

        var unpaidRows: [InterestRow] = []
        let effectiveRate: Double
        let unpaidInterest: Int
        let totalRedeemAmount: Int

        if billedDays == 0 {
            if periods.isEmpty {
                periods.append(
                    InterestRow(
                        periodIndex: periodIdx,
                        startDate: effectiveStart,
                        endDate: targetDay,
                        daysInPeriod: 0,
                        periodDays: pDays,
                        basePrincipal: basePrincipal,
                        effectiveRatePercent: 0.0,
                        interestAmount: 0,
                        status: "Đang tính",
                        feeType: lowVeh ? "flat" : "tiered"
                    )
                )
            }
            effectiveRate = 0.0
            unpaidInterest = 0
            totalRedeemAmount = basePrincipal
        } else {
            var remaining = billedDays
            var cursor = effectiveStart

            while remaining > 0 {
                let chunk = min(pDays, remaining)
                let nxt = addDays(chunk, to: cursor)
                let isFull = (chunk == pDays)

                let rowInterest: Int
                let effRate: Double
                let feeType: String
                if lowVeh {
                    rowInterest = vehicleLowFee
                    effRate = basePrincipal > 0
                        ? ((Double(vehicleLowFee) / Double(basePrincipal) * 100.0) * 100.0).rounded() / 100.0
                        : 0.0
                    feeType = "flat"
                } else {
                    let tier = getTierRateAndPeriod(
                        category: category,
                        days: chunk,
                        principal: basePrincipal,
                        collateralValue: collatVal
                    )
                    effRate = tier.ratePercent
                    rowInterest = roundVnd(
                        Decimal(basePrincipal) * Decimal(tier.ratePercent) / Decimal(100),
                        unit: roundUnit
                    )
                    feeType = "tiered"
                }

                let row = InterestRow(
                    periodIndex: periodIdx,
                    startDate: cursor,
                    endDate: nxt,
                    daysInPeriod: chunk,
                    periodDays: pDays,
                    basePrincipal: basePrincipal,
                    effectiveRatePercent: effRate,
                    interestAmount: rowInterest,
                    status: isFull ? "Chưa đóng" : "Đang tính",
                    feeType: feeType
                )
                periods.append(row)
                unpaidRows.append(row)

                periodIdx += 1
                cursor = nxt
                remaining -= chunk
            }

            unpaidInterest = unpaidRows.reduce(0) { $0 + $1.interestAmount }
            totalRedeemAmount = basePrincipal + unpaidInterest
            if lowVeh {
                effectiveRate = basePrincipal > 0
                    ? ((Double(unpaidInterest) / Double(basePrincipal) * 100.0) * 100.0).rounded() / 100.0
                    : 0.0
            } else {
                effectiveRate = unpaidRows.last?.effectiveRatePercent ?? 0.0
            }
        }

        // 3. Due date & status
        let dueDate = addDays(pDays, to: effectiveStart)
        let daysUntilDue = daysBetween(targetDay, dueDate)
        let dueStatus: DueStatus
        if daysUntilDue < 0 {
            dueStatus = .overdue
        } else if daysUntilDue <= dueSoonDays {
            dueStatus = .dueSoon
        } else {
            dueStatus = .onTime
        }

        let defaultRate = lowVeh ? 0.0 : 4.0

        return InterestCalculation(
            principal: basePrincipal,
            effectivePrincipal: basePrincipal,
            category: category,
            collateralValue: collatVal,
            periodDays: pDays,
            ratePercent: defaultRate,
            startDate: pawnDay,
            targetDate: targetDay,
            elapsedDays: elapsedDays,
            billedDays: billedDays,
            effectiveRatePercent: effectiveRate,
            unpaidInterest: unpaidInterest,
            totalRedeemAmount: totalRedeemAmount,
            periods: periods,
            currentPeriodDueDate: dueDate,
            daysUntilDue: daysUntilDue,
            dueStatus: dueStatus,
            isLowVehicle: lowVeh
        )
    }

    // MARK: - Pay Extension Periods

    static func calculatePayPeriods(
        principal: Int,
        category: AssetCategory,
        pawnDate: Date,
        paidUntilDate: Date? = nil,
        numPeriods: Int = 1,
        collateralValue: Int = 0,
        periodDays: Int? = nil,
        roundUnit: Int = 1000
    ) throws -> PayPeriodsResult {
        guard (1...1000).contains(numPeriods) else {
            throw PawnError.validation("Số kỳ đóng lãi phải từ 1 đến 1000.")
        }
        guard principal >= 0 else {
            throw PawnError.validation("Tiền gốc không được âm.")
        }
        guard collateralValue >= 0 else {
            throw PawnError.validation("Giá trị tài sản không được âm.")
        }

        let lowVeh = (category == .vehicle && isVehicleLow(principal: principal, collateralValue: collateralValue))
        let pDays: Int
        if let customPeriod = periodDays, customPeriod > 0, customPeriod <= 3650 {
            pDays = customPeriod
        } else {
            pDays = lowVeh ? vehicleLowPeriod : category.defaultPeriodDays
        }

        let pawnDay = calendar.startOfDay(for: pawnDate)
        let paidDay = paidUntilDate.map { calendar.startOfDay(for: $0) }
        let startDay = (paidDay != nil && paidDay! > pawnDay) ? paidDay! : pawnDay

        let priorDays = max(0, daysBetween(pawnDay, startDay))
        let priorPeriods = priorDays / pDays

        var rows: [InterestRow] = []
        var cursor = startDay

        for i in 1...numPeriods {
            let nxt = addDays(pDays, to: cursor)
            let rowInterest: Int
            let effRate: Double
            let feeType: String

            if lowVeh {
                rowInterest = vehicleLowFee
                effRate = principal > 0
                    ? ((Double(vehicleLowFee) / Double(principal) * 100.0) * 100.0).rounded() / 100.0
                    : 0.0
                feeType = "flat"
            } else {
                let maxRate = 4.0
                effRate = maxRate
                rowInterest = roundVnd(
                    Decimal(principal) * Decimal(maxRate) / Decimal(100),
                    unit: roundUnit
                )
                feeType = "tiered"
            }

            rows.append(
                InterestRow(
                    periodIndex: priorPeriods + i,
                    startDate: cursor,
                    endDate: nxt,
                    daysInPeriod: pDays,
                    periodDays: pDays,
                    basePrincipal: principal,
                    effectiveRatePercent: effRate,
                    interestAmount: rowInterest,
                    status: "Dự kiến đóng",
                    feeType: feeType
                )
            )
            cursor = nxt
        }

        let totalInterest = rows.reduce(0) { $0 + $1.interestAmount }
        return PayPeriodsResult(
            interestAmount: totalInterest,
            daysCovered: numPeriods * pDays,
            newPaidUntilDate: cursor,
            periods: rows
        )
    }

    // MARK: - Rate Table Presentation Helpers

    static func rateTableRows(for category: AssetCategory, isLowVehicle: Bool) -> [(range: String, rate: String, note: String)] {
        if category == .vehicle {
            if isLowVehicle {
                return [
                    ("Dưới 11 triệu", "250.000 đ / kỳ", "Phí giữ xe cố định 15 ngày. Cùng ngày = 250.000 đ. Quá kỳ tính tiếp 250k/kỳ.")
                ]
            }
            return [
                ("1 – 5 ngày", "1,5%", "Kỳ 30 ngày"),
                ("6 – 10 ngày", "2,0%", "Kỳ 30 ngày"),
                ("11 – 15 ngày", "2,5%", "Kỳ 30 ngày"),
                ("16 – 20 ngày", "3,0%", "Kỳ 30 ngày"),
                ("21 – 26 ngày", "3,5%", "Kỳ 30 ngày"),
                ("27 – 30 ngày", "4,0%", "Đủ kỳ 30 ngày"),
            ]
        }
        return [
            ("1 – 5 ngày", "2,0%", "Kỳ 15 ngày"),
            ("6 – 10 ngày", "3,0%", "Kỳ 15 ngày"),
            ("11 – 15 ngày", "4,0%", "Đủ kỳ 15 ngày"),
        ]
    }

    // MARK: - Date Helpers

    private static func daysBetween(_ start: Date, _ end: Date) -> Int {
        calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    private static func addDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }
}
