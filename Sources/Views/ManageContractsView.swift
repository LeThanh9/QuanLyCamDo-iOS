// Swift 5.9+ | ManageContractsView.swift | iOS 17.0+ | QuanLyCamDo
import SwiftUI

struct ManageContractsView: View {
    @Environment(PawnStore.self) private var store

    @State private var searchText = ""
    @State private var statusFilter = "all"
    @State private var categoryFilter: AssetCategory? = nil
    @State private var selectedContractID: UUID?

    private let statusChips: [(id: String, label: String, color: Color)] = [
        ("all", "Tất cả", LiquidTheme.primaryAccent),
        ("on_time", "Còn hạn", LiquidTheme.emerald),
        ("due_soon", "Sắp đến hạn", LiquidTheme.amber),
        ("overdue", "Quá hạn", LiquidTheme.rose),
        ("redeemed", "Đã chuộc", LiquidTheme.cyanGlow),
        ("cancelled", "Đã hủy", .gray)
    ]

    private var stats: DashboardStats {
        store.dashboardStats()
    }

    private var filtered: [Contract] {
        store.filteredContracts(
            search: searchText,
            statusFilter: statusFilter,
            categoryFilter: categoryFilter
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                kpiGrid
                searchAndFilters
                contractsList
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 100)
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: Binding(
            get: { selectedContractID != nil },
            set: { if !$0 { selectedContractID = nil } }
        )) {
            if let id = selectedContractID {
                ContractDetailSheet(contractId: id)
                    .environment(store)
            }
        }
    }

    private var kpiGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            GlassKPICard(
                title: "Đang cầm",
                value: "\(stats.totalActiveCount) phiếu",
                subtitle: "Gốc: \(Formatters.vnd(stats.activePrincipalSum))",
                icon: "briefcase.fill",
                accent: LiquidTheme.primaryAccent
            )
            GlassKPICard(
                title: "Sắp đến hạn",
                value: "\(stats.dueSoonCount) phiếu",
                subtitle: "Trong \(store.settings.dueSoonDays) ngày tới",
                icon: "clock.badge.exclamationmark.fill",
                accent: LiquidTheme.amber
            )
            GlassKPICard(
                title: "Quá hạn",
                value: "\(stats.overdueCount) phiếu",
                subtitle: "Cần nhắc khách",
                icon: "exclamationmark.octagon.fill",
                accent: LiquidTheme.rose
            )
            GlassKPICard(
                title: "Lãi đã thu",
                value: Formatters.vnd(stats.totalInterestCollected),
                subtitle: "\(stats.redeemedCount) phiếu đã chuộc",
                icon: "banknote.fill",
                accent: LiquidTheme.emerald
            )
        }
    }

    private var searchAndFilters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Tìm mã phiếu, tên, SĐT, CCCD, biển số...", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .glassInput()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(statusChips, id: \.id) { chip in
                        let selected = (statusFilter == chip.id)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                statusFilter = chip.id
                            }
                        } label: {
                            Text(chip.label)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .floatingGlassPill(isSelected: selected, accent: chip.color)
                                .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip(title: "Mọi loại", category: nil)
                    ForEach(AssetCategory.allCases) { cat in
                        categoryChip(title: cat.displayName, category: cat)
                    }
                }
            }
        }
    }

    private func categoryChip(title: String, category: AssetCategory?) -> some View {
        let selected = (categoryFilter == category)
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                categoryFilter = category
            }
        } label: {
            Text(title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .floatingGlassPill(isSelected: selected, accent: LiquidTheme.indigoDeep)
                .foregroundStyle(selected ? .white : .secondary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var contractsList: some View {
        if filtered.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Không có hợp đồng phù hợp")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Thử thay đổi bộ lọc hoặc tạo phiếu cầm đồ mới.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
            .glassCard()
        } else {
            LazyVStack(spacing: 12) {
                ForEach(filtered) { contract in
                    let calc = store.calculateInterest(for: contract)
                    Button {
                        selectedContractID = contract.id
                    } label: {
                        ContractRowCard(contract: contract, calc: calc)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct ContractRowCard: View {
    let contract: Contract
    let calc: InterestCalculation

    private var badgeColor: Color {
        switch calc.dueStatus {
        case .onTime: return LiquidTheme.emerald
        case .dueSoon: return LiquidTheme.amber
        case .overdue: return LiquidTheme.rose
        case .redeemed: return LiquidTheme.cyanGlow
        case .cancelled: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text(contract.ticketCode)
                    .font(.caption.monospaced().weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(LiquidTheme.primaryAccent.opacity(0.14), in: Capsule())
                    .foregroundStyle(LiquidTheme.primaryAccent)

                Text(contract.itemCategory.displayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(calc.dueStatus.rawValue)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(badgeColor.opacity(0.16), in: Capsule())
                    .foregroundStyle(badgeColor)
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(contract.customerName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("\(contract.itemName)\(contract.licensePlate.isEmpty ? "" : " • \(contract.licensePlate)")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(Formatters.vnd(contract.principal))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    if contract.status == .active {
                        Text("Lãi: \(Formatters.vnd(calc.unpaidInterest))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(badgeColor)
                    } else if let redeemed = contract.redeemedAmount {
                        Text("Chuộc: \(Formatters.vnd(redeemed))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LiquidTheme.cyanGlow)
                    }
                }
            }

            HStack {
                Label(Formatters.date(contract.pawnDate), systemImage: "calendar")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                if contract.status == .active {
                    Text("Hạn: \(Formatters.date(calc.currentPeriodDueDate))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .glassCard(cornerRadius: 20, padding: 14, accentStrip: badgeColor)
    }
}
