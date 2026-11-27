// Swift 5.9+ | ContractDetailSheet.swift | iOS 17.0+ | QuanLyCamDo
import PhotosUI
import SwiftUI
import UIKit

struct ContractDetailSheet: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let contractId: UUID

    @State private var simulatedDate = Date()
    @State private var showPaySheet = false
    @State private var showRedeemSheet = false
    @State private var showEditSheet = false
    @State private var showCancelAlert = false
    @State private var cancelReason = ""

    @State private var shareFileURL: URL?
    @State private var zoomImage: UIImage?
    @State private var zoomTitle = ""

    @State private var alertMessage = ""
    @State private var showAlert = false

    private var contract: Contract? {
        store.contracts.first(where: { $0.id == contractId })
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()

                if let contract {
                    let calc = store.calculateInterest(for: contract, targetDate: simulatedDate)
                    ScrollView {
                        VStack(spacing: 16) {
                            headerCard(contract: contract, calc: calc)
                            simulatorCard(contract: contract, calc: calc)
                            if contract.status == .active {
                                actionsCard(contract: contract)
                            }
                            cccdCard(contract: contract)
                            paymentsCard(contract: contract)
                            auditCard(contract: contract)
                        }
                        .padding(16)
                    }
                    .sheet(isPresented: $showPaySheet) {
                        PayInterestSheet(contract: contract)
                            .environment(store)
                    }
                    .sheet(isPresented: $showRedeemSheet) {
                        RedeemContractSheet(contract: contract, defaultDate: simulatedDate)
                            .environment(store)
                    }
                    .sheet(isPresented: $showEditSheet) {
                        EditContractSheet(contract: contract)
                            .environment(store)
                    }
                    .sheet(isPresented: Binding(
                        get: { shareFileURL != nil },
                        set: { if !$0 { shareFileURL = nil } }
                    )) {
                        if let url = shareFileURL {
                            ShareSheet(activityItems: [url])
                        }
                    }
                    .sheet(isPresented: Binding(
                        get: { zoomImage != nil },
                        set: { if !$0 { zoomImage = nil } }
                    )) {
                        CCCDZoomSheet(title: zoomTitle, image: zoomImage)
                    }
                } else {
                    Text("Không tìm thấy hợp đồng.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(contract?.ticketCode ?? "Chi tiết")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let contract {
                        Button {
                            let calc = store.calculateInterest(for: contract, targetDate: simulatedDate)
                            if let url = ReceiptRenderer.renderTemporaryPNGFile(
                                contract: contract,
                                settings: store.settings,
                                calculation: calc
                            ) {
                                shareFileURL = url
                            } else {
                                alertMessage = "Không thể xuất ảnh biên nhận."
                                showAlert = true
                            }
                        } label: {
                            Label("Biên nhận", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
            .alert("Hủy phiếu cầm đồ", isPresented: $showCancelAlert) {
                TextField("Nhập lý do hủy (bắt buộc)", text: $cancelReason)
                Button("Xác nhận hủy", role: .destructive) {
                    performCancel()
                }
                Button("Đóng", role: .cancel) { cancelReason = "" }
            } message: {
                Text("Thao tác này không thể hoàn tác và sẽ ghi vào nhật ký SHA-256.")
            }
            .alert("Thông báo", isPresented: $showAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    private func headerCard(contract: Contract, calc: InterestCalculation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(contract.customerName)
                        .font(.title3.weight(.bold))
                    Text("\(contract.phone) • CCCD: \(contract.cccdNumber)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(calc.dueStatus.rawValue)
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(statusColor(calc.dueStatus).opacity(0.16), in: Capsule())
                    .foregroundStyle(statusColor(calc.dueStatus))
            }

            Divider()

            infoRow("Tài sản", "\(contract.itemName) (\(contract.itemCategory.displayName))")
            if !contract.licensePlate.isEmpty {
                infoRow("Biển số xe", contract.licensePlate)
            }
            if !contract.conditionNote.isEmpty {
                infoRow("Tình trạng", contract.conditionNote)
            }
            infoRow("Ngày cầm", Formatters.date(contract.pawnDate))
            infoRow("Giá trị ước tính", Formatters.vnd(contract.collateralValue))
            infoRow("Tiền gốc", Formatters.vnd(contract.principal), bold: true)
            infoRow("Đã đóng lãi", Formatters.vnd(contract.totalInterestPaid))
            if let paidUntil = contract.interestPaidUntil {
                infoRow("Đóng lãi đến", Formatters.date(paidUntil))
            }
        }
        .glassCard(accentStrip: statusColor(calc.dueStatus))
    }

    private func simulatorCard(contract: Contract, calc: InterestCalculation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Tính lãi theo ngày", systemImage: "calendar.badge.clock")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.amber)

            if contract.status == .active {
                DatePicker("Ngày tính lãi", selection: $simulatedDate, displayedComponents: .date)
                    .font(.subheadline)
            }

            infoRow("Số ngày tính lãi", "\(calc.billedDays) ngày (thực tế \(calc.elapsedDays) ngày)")
            infoRow("Lãi suất áp dụng", "\(String(format: "%.1f", calc.effectiveRatePercent))% / \(calc.periodDays) ngày")
            infoRow("Lãi chưa đóng", Formatters.vnd(calc.unpaidInterest), bold: true)
            infoRow("Tổng tiền chuộc", Formatters.vnd(calc.totalRedeemAmount), bold: true)

            if !calc.periods.isEmpty {
                Divider()
                Text("Chi tiết các kỳ")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                ForEach(calc.periods) { row in
                    HStack {
                        Text("Kỳ \(row.periodIndex) (\(row.daysInPeriod)d)")
                            .font(.caption2.weight(.semibold))
                        Spacer()
                        Text(row.status)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(Formatters.vnd(row.interestAmount))
                            .font(.caption.weight(.bold))
                    }
                }
            }
        }
        .glassCard()
    }

    private func actionsCard(contract: Contract) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    showPaySheet = true
                } label: {
                    Label("Đóng lãi", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(LiquidTheme.primaryAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    showRedeemSheet = true
                } label: {
                    Label("Chuộc đồ", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(LiquidTheme.emerald, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    showEditSheet = true
                } label: {
                    Label("Chỉnh sửa", systemImage: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .floatingGlassPill()
                }
                .buttonStyle(.plain)

                Button {
                    cancelReason = ""
                    showCancelAlert = true
                } label: {
                    Label("Hủy phiếu", systemImage: "xmark.octagon")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LiquidTheme.rose)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .floatingGlassPill()
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard()
    }

    private func cccdCard(contract: Contract) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Ảnh CCCD đính kèm", systemImage: "person.crop.rectangle.stack")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.indigoDeep)

            HStack(spacing: 12) {
                cccdThumbnail(path: contract.cccdFrontPath, title: "Mặt trước CCCD")
                cccdThumbnail(path: contract.cccdBackPath, title: "Mặt sau CCCD")
            }
        }
        .glassCard()
    }

    private func cccdThumbnail(path: String, title: String) -> some View {
        let image = store.loadCCCDImage(relativePath: path)
        return Button {
            if let image {
                zoomTitle = title
                zoomImage = image
            }
        } label: {
            VStack(spacing: 6) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 100)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.secondary.opacity(0.15))
                        .frame(height: 100)
                        .overlay {
                            Text("Không có ảnh")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                }
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func paymentsCard(contract: Contract) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Lịch sử giao dịch (\(contract.payments.count))", systemImage: "list.bullet.rectangle.portrait")
                .font(.subheadline.weight(.bold))

            if contract.payments.isEmpty {
                Text("Chưa có giao dịch đóng lãi hoặc chuộc đồ.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(contract.payments.reversed()) { pay in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pay.paymentType.displayName)
                                .font(.caption.weight(.bold))
                            Text(Formatters.dateTime(pay.paymentDate))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if !pay.note.isEmpty {
                                Text(pay.note)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        Spacer()
                        Text(Formatters.vnd(pay.amount))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(LiquidTheme.emerald)
                    }
                    Divider()
                }
            }
        }
        .glassCard()
    }

    private func auditCard(contract: Contract) -> some View {
        let entries = store.auditHistory(for: contract.ticketCode)
        return VStack(alignment: .leading, spacing: 8) {
            Label("Nhật ký SHA-256 (\(entries.count))", systemImage: "lock.shield")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.cyanGlow)

            ForEach(entries.suffix(5).reversed()) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text("#\(entry.seq) • \(entry.action)")
                        .font(.caption2.monospaced().weight(.bold))
                    Text(entry.summary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Divider()
            }
        }
        .glassCard()
    }

    private func infoRow(_ label: String, _ value: String, bold: Bool = false) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(bold ? .subheadline.weight(.bold) : .caption.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
    }

    private func statusColor(_ status: DueStatus) -> Color {
        switch status {
        case .onTime: return LiquidTheme.emerald
        case .dueSoon: return LiquidTheme.amber
        case .overdue: return LiquidTheme.rose
        case .redeemed: return LiquidTheme.cyanGlow
        case .cancelled: return .gray
        }
    }

    private func performCancel() {
        do {
            try store.cancelContract(contractId: contractId, reason: cancelReason)
            cancelReason = ""
        } catch {
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }
}

// MARK: - Pay Interest Sheet
private struct PayInterestSheet: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let contract: Contract
    @State private var numPeriods = 1
    @State private var payDate = Date()
    @State private var note = ""
    @State private var errorMessage = ""
    @State private var showError = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Số kỳ đóng lãi") {
                    Stepper("Đóng \(numPeriods) kỳ", value: $numPeriods, in: 1...12)
                    DatePicker("Ngày đóng", selection: $payDate, displayedComponents: .date)
                    TextField("Ghi chú (tuỳ chọn)", text: $note)
                }

                if let preview = try? store.previewPayPeriods(for: contract, numPeriods: numPeriods) {
                    Section("Dự kiến thanh toán") {
                        LabeledContent("Số tiền lãi", value: Formatters.vnd(preview.interestAmount))
                        LabeledContent("Số ngày gia hạn", value: "\(preview.daysCovered) ngày")
                        LabeledContent("Đóng lãi đến ngày", value: Formatters.date(preview.newPaidUntilDate))
                    }
                }
            }
            .navigationTitle("Đóng lãi • \(contract.ticketCode)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xác nhận") {
                        do {
                            try store.payInterest(
                                contractId: contract.id,
                                numPeriods: numPeriods,
                                payDate: payDate,
                                note: note
                            )
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                            showError = true
                        }
                    }
                }
            }
            .alert("Lỗi", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }
}

// MARK: - Redeem Contract Sheet
private struct RedeemContractSheet: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let contract: Contract
    @State private var redeemDate: Date
    @State private var note = ""
    @State private var errorMessage = ""
    @State private var showError = false

    init(contract: Contract, defaultDate: Date) {
        self.contract = contract
        _redeemDate = State(initialValue: defaultDate)
    }

    var body: some View {
        let calc = store.calculateInterest(for: contract, targetDate: redeemDate)
        NavigationStack {
            Form {
                Section("Thông tin tất toán") {
                    DatePicker("Ngày chuộc", selection: $redeemDate, displayedComponents: .date)
                    TextField("Ghi chú (tuỳ chọn)", text: $note)
                }
                Section("Chi tiết tiền chuộc") {
                    LabeledContent("Tiền gốc", value: Formatters.vnd(contract.principal))
                    LabeledContent("Lãi còn lại (\(calc.billedDays) ngày)", value: Formatters.vnd(calc.unpaidInterest))
                    LabeledContent("Tổng cộng", value: Formatters.vnd(calc.totalRedeemAmount))
                        .fontWeight(.bold)
                }
            }
            .navigationTitle("Chuộc đồ • \(contract.ticketCode)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tất toán") {
                        do {
                            try store.redeemContract(
                                contractId: contract.id,
                                redeemDate: redeemDate,
                                note: note
                            )
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                            showError = true
                        }
                    }
                }
            }
            .alert("Lỗi", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }
}

// MARK: - Edit Contract Sheet
private struct EditContractSheet: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let contract: Contract

    @State private var customerName: String
    @State private var phone: String
    @State private var cccdNumber: String
    @State private var itemName: String
    @State private var itemCategory: AssetCategory
    @State private var licensePlate: String
    @State private var collateralText: String
    @State private var principalText: String
    @State private var pawnDate: Date
    @State private var conditionNote: String
    @State private var reason = ""

    @State private var frontItem: PhotosPickerItem?
    @State private var backItem: PhotosPickerItem?
    @State private var newFrontData: Data?
    @State private var newBackData: Data?

    @State private var errorMessage = ""
    @State private var showError = false

    init(contract: Contract) {
        self.contract = contract
        _customerName = State(initialValue: contract.customerName)
        _phone = State(initialValue: contract.phone)
        _cccdNumber = State(initialValue: contract.cccdNumber)
        _itemName = State(initialValue: contract.itemName)
        _itemCategory = State(initialValue: contract.itemCategory)
        _licensePlate = State(initialValue: contract.licensePlate)
        _collateralText = State(initialValue: "\(contract.collateralValue)")
        _principalText = State(initialValue: "\(contract.principal)")
        _pawnDate = State(initialValue: contract.pawnDate)
        _conditionNote = State(initialValue: contract.conditionNote)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Lý do chỉnh sửa (Bắt buộc)") {
                    TextField("VD: Khách đổi số điện thoại / sửa biển số", text: $reason)
                }

                Section("Khách hàng") {
                    TextField("Họ tên", text: $customerName)
                    TextField("Số điện thoại", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("Số CCCD", text: $cccdNumber)
                        .keyboardType(.numberPad)
                }

                Section("Tài sản & Khoản vay") {
                    Picker("Loại tài sản", selection: $itemCategory) {
                        ForEach(AssetCategory.allCases) { cat in
                            Text(cat.displayName).tag(cat)
                        }
                    }
                    TextField("Tên món đồ", text: $itemName)
                    if itemCategory.requiresPlate {
                        TextField("Biển số xe *", text: $licensePlate)
                    }
                    TextField("Giá trị ước tính", text: $collateralText)
                        .keyboardType(.numberPad)
                    TextField("Số tiền cầm", text: $principalText)
                        .keyboardType(.numberPad)
                    DatePicker("Ngày cầm", selection: $pawnDate, displayedComponents: .date)
                    TextField("Tình trạng", text: $conditionNote)
                }

                Section("Cập nhật ảnh CCCD (Tuỳ chọn)") {
                    PhotosPicker("Chọn ảnh mặt trước mới", selection: $frontItem, matching: .images)
                    if newFrontData != nil {
                        Text("Đã chọn ảnh mặt trước mới").font(.caption).foregroundStyle(LiquidTheme.emerald)
                    }
                    PhotosPicker("Chọn ảnh mặt sau mới", selection: $backItem, matching: .images)
                    if newBackData != nil {
                        Text("Đã chọn ảnh mặt sau mới").font(.caption).foregroundStyle(LiquidTheme.emerald)
                    }
                }
            }
            .navigationTitle("Sửa phiếu • \(contract.ticketCode)")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: frontItem) { _, item in
                Task { newFrontData = try? await item?.loadTransferable(type: Data.self) }
            }
            .onChange(of: backItem) { _, item in
                Task { newBackData = try? await item?.loadTransferable(type: Data.self) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") { save() }
                }
            }
            .alert("Không thể lưu", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }

    private func save() {
        do {
            try store.updateContract(
                contractId: contract.id,
                customerName: customerName,
                phone: phone,
                cccdNumber: cccdNumber,
                itemName: itemName,
                itemCategory: itemCategory,
                licensePlate: licensePlate,
                collateralValue: Formatters.parseDigits(collateralText),
                principal: Formatters.parseDigits(principalText),
                pawnDate: pawnDate,
                conditionNote: conditionNote,
                periodDays: contract.periodDays,
                ratePercent: contract.ratePercent,
                reason: reason,
                frontImageData: newFrontData,
                backImageData: newBackData
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }
}

// MARK: - CCCD Zoom Sheet
private struct CCCDZoomSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let image: UIImage?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
