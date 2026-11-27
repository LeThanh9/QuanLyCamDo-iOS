// Swift 5.9+ | CreateContractView.swift | iOS 17.0+ | QuanLyCamDo
import PhotosUI
import SwiftUI
import UIKit

struct CreateContractView: View {
    @Environment(PawnStore.self) private var store
    var onContractCreated: (() -> Void)? = nil

    @State private var customerName = ""
    @State private var phone = ""
    @State private var cccdNumber = ""
    @State private var itemCategory: AssetCategory = .phone
    @State private var itemName = ""
    @State private var licensePlate = ""
    @State private var collateralValueText = ""
    @State private var principalText = ""
    @State private var conditionNote = ""
    @State private var pawnDate = Date()

    @State private var frontPickerItem: PhotosPickerItem?
    @State private var backPickerItem: PhotosPickerItem?
    @State private var frontImageData: Data?
    @State private var backImageData: Data?
    @State private var frontPreviewImage: UIImage?
    @State private var backPreviewImage: UIImage?

    @State private var activeCameraSide: CCCDSide?
    @State private var showCameraUnavailableAlert = false

    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showAlert = false
    @State private var createdSuccessfully = false

    enum CCCDSide: String, Identifiable {
        case front
        case back
        var id: String { rawValue }
        var title: String { self == .front ? "Mặt trước CCCD" : "Mặt sau CCCD" }
    }

    private var principalValue: Int { Formatters.parseDigits(principalText) }
    private var collateralValue: Int { Formatters.parseDigits(collateralValueText) }

    private var blacklistMatches: [BlacklistEntry] {
        store.checkBlacklist(name: customerName, cccdNumber: cccdNumber, phone: phone)
    }

    private var livePreview: InterestCalculation? {
        guard principalValue > 0 else { return nil }
        return store.previewInterest(
            principal: principalValue,
            category: itemCategory,
            pawnDate: pawnDate,
            targetDate: pawnDate,
            paidUntilDate: nil,
            collateralValue: collateralValue
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !blacklistMatches.isEmpty {
                    blacklistWarningBanner
                }

                customerSection
                assetSection
                financialSection
                cccdCaptureSection
                livePreviewSection
                submitButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 100)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: frontPickerItem) { _, newItem in
            loadPhoto(from: newItem, side: .front)
        }
        .onChange(of: backPickerItem) { _, newItem in
            loadPhoto(from: newItem, side: .back)
        }
        .sheet(item: $activeCameraSide) { side in
            SafeCameraPicker { image in
                if let data = image.jpegData(compressionQuality: 0.9) {
                    applyImageData(data, uiImage: image, side: side)
                }
            }
            .ignoresSafeArea()
        }
        .alert("Không có Camera", isPresented: $showCameraUnavailableAlert) {
            Button("Đóng", role: .cancel) {}
        } message: {
            Text("Thiết bị này không hỗ trợ Camera trực tiếp. Vui lòng chọn ảnh từ Thư viện.")
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("OK") {
                if createdSuccessfully {
                    createdSuccessfully = false
                    onContractCreated?()
                }
            }
        } message: {
            Text(alertMessage)
        }
    }

    // MARK: - Sections

    private var blacklistWarningBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(LiquidTheme.rose)
                Text("Cảnh báo Danh sách đen (\(blacklistMatches.count))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(LiquidTheme.rose)
            }
            ForEach(blacklistMatches.prefix(2)) { entry in
                Text("• \(entry.name) (\(entry.cccdNumber.isEmpty ? entry.phone : entry.cccdNumber)): \(entry.reason)")
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 18, padding: 14, accentStrip: LiquidTheme.rose)
    }

    private var customerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Thông tin khách hàng", systemImage: "person.text.rectangle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.primaryAccent)

            TextField("Họ và tên khách hàng *", text: $customerName)
                .textInputAutocapitalization(.words)
                .glassInput()

            HStack(spacing: 10) {
                TextField("Số điện thoại *", text: $phone)
                    .keyboardType(.phonePad)
                    .glassInput()

                TextField("Số CCCD / CMND *", text: $cccdNumber)
                    .keyboardType(.numberPad)
                    .glassInput()
            }
        }
        .glassCard()
    }

    private var assetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Tài sản cầm cố", systemImage: "shippingbox.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.cyanGlow)

            Picker("Loại tài sản", selection: $itemCategory) {
                ForEach(AssetCategory.allCases) { cat in
                    Text(cat.displayName).tag(cat)
                }
            }
            .pickerStyle(.segmented)

            TextField("Tên món đồ (VD: iPhone 15 Pro Max, Wave Alpha...)*", text: $itemName)
                .glassInput()

            if itemCategory.requiresPlate {
                TextField("Biển số xe (Bắt buộc) *", text: $licensePlate)
                    .textInputAutocapitalization(.characters)
                    .glassInput()
            }

            TextField("Tình trạng tài sản / Ghi chú", text: $conditionNote)
                .glassInput()
        }
        .glassCard()
    }

    private var financialSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Giá trị & Ngày cầm", systemImage: "banknote.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.emerald)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Giá trị ước tính")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("0 ₫", text: $collateralValueText)
                        .keyboardType(.numberPad)
                        .glassInput()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Số tiền cầm (Gốc) *")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("0 ₫", text: $principalText)
                        .keyboardType(.numberPad)
                        .glassInput()
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([2_000_000, 5_000_000, 10_000_000, 20_000_000, 50_000_000], id: \.self) { amount in
                        Button {
                            principalText = "\(amount)"
                        } label: {
                            Text(Formatters.vnd(amount))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .floatingGlassPill(isSelected: principalValue == amount)
                                .foregroundStyle(principalValue == amount ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            DatePicker("Ngày cầm", selection: $pawnDate, displayedComponents: .date)
                .font(.subheadline.weight(.medium))
        }
        .glassCard()
    }

    private var cccdCaptureSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Ảnh CCCD 2 mặt (Bắt buộc)", systemImage: "camera.viewfinder")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LiquidTheme.indigoDeep)

            HStack(spacing: 12) {
                cccdSlot(
                    title: "Mặt trước *",
                    image: frontPreviewImage,
                    pickerItem: $frontPickerItem,
                    side: .front
                )
                cccdSlot(
                    title: "Mặt sau *",
                    image: backPreviewImage,
                    pickerItem: $backPickerItem,
                    side: .back
                )
            }
        }
        .glassCard()
    }

    private func cccdSlot(
        title: String,
        image: UIImage?,
        pickerItem: Binding<PhotosPickerItem?>,
        side: CCCDSide
    ) -> some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.secondary.opacity(0.12))
                    .frame(height: 105)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 105)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "person.crop.rectangle")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text(title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 6) {
                PhotosPicker(selection: pickerItem, matching: .images) {
                    Label("Thư viện", systemImage: "photo")
                        .font(.caption2.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .floatingGlassPill()
                }
                .buttonStyle(.plain)

                Button {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        activeCameraSide = side
                    } else {
                        showCameraUnavailableAlert = true
                    }
                } label: {
                    Label("Chụp", systemImage: "camera.fill")
                        .font(.caption2.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .floatingGlassPill()
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var livePreviewSection: some View {
        if let preview = livePreview {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Dự tính lãi suất", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(LiquidTheme.amber)
                    Spacer()
                    if preview.isLowVehicle {
                        Text("Xe cầm thấp")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(LiquidTheme.amber.opacity(0.18), in: Capsule())
                            .foregroundStyle(LiquidTheme.amber)
                    }
                }

                HStack {
                    Text("Kỳ hạn: \(preview.periodDays) ngày")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Lãi suất: \(String(format: "%.1f", preview.effectiveRatePercent))%")
                        .font(.caption.weight(.semibold))
                }

                HStack {
                    Text("Lãi tối thiểu / ngày đầu")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Formatters.vnd(preview.unpaidInterest))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(LiquidTheme.primaryAccent)
                }

                HStack {
                    Text("Đến hạn kỳ 1")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Formatters.date(preview.currentPeriodDueDate))
                        .font(.caption.weight(.semibold))
                }
            }
            .glassCard(cornerRadius: 20, padding: 14, accentStrip: LiquidTheme.amber)
        }
    }

    private var submitButton: some View {
        Button {
            submitContract()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                Text("Tạo phiếu cầm đồ")
                    .font(.headline.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(LiquidTheme.primaryGradient(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: LiquidTheme.primaryAccent.opacity(0.35), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func loadPhoto(from item: PhotosPickerItem?, side: CCCDSide) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let uiImage = UIImage(data: data) {
                await MainActor.run {
                    applyImageData(data, uiImage: uiImage, side: side)
                }
            }
        }
    }

    private func applyImageData(_ data: Data, uiImage: UIImage, side: CCCDSide) {
        switch side {
        case .front:
            frontImageData = data
            frontPreviewImage = uiImage
        case .back:
            backImageData = data
            backPreviewImage = uiImage
        }
    }

    private func submitContract() {
        guard let frontData = frontImageData, let backData = backImageData else {
            alertTitle = "Thiếu ảnh CCCD"
            alertMessage = "Vui lòng chụp hoặc chọn đủ ảnh CCCD mặt trước và mặt sau."
            showAlert = true
            return
        }

        do {
            let created = try store.createContract(
                customerName: customerName,
                phone: phone,
                cccdNumber: cccdNumber,
                itemName: itemName,
                itemCategory: itemCategory,
                licensePlate: licensePlate,
                collateralValue: collateralValue,
                principal: principalValue,
                pawnDate: pawnDate,
                conditionNote: conditionNote,
                periodDays: nil,
                ratePercent: nil,
                frontImageData: frontData,
                backImageData: backData
            )
            resetForm()
            createdSuccessfully = true
            alertTitle = "Tạo phiếu thành công"
            alertMessage = "Đã lưu phiếu \(created.ticketCode) cho khách hàng \(created.customerName)."
            showAlert = true
        } catch {
            alertTitle = "Không thể tạo phiếu"
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }

    private func resetForm() {
        customerName = ""
        phone = ""
        cccdNumber = ""
        itemName = ""
        licensePlate = ""
        collateralValueText = ""
        principalText = ""
        conditionNote = ""
        pawnDate = Date()
        frontPickerItem = nil
        backPickerItem = nil
        frontImageData = nil
        backImageData = nil
        frontPreviewImage = nil
        backPreviewImage = nil
    }
}

// MARK: - Safe UIImagePickerController Camera Wrapper
struct SafeCameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    var onImagePicked: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        } else {
            picker.sourceType = .photoLibrary
        }
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: SafeCameraPicker

        init(parent: SafeCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImagePicked(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
