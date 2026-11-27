// Swift 5.9+ | SettingsView.swift | iOS 17.0+ | QuanLyCamDo
import SwiftUI

struct SettingsView: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var shopName = ""
    @State private var shopPhone = ""
    @State private var shopAddress = ""
    @State private var roundUnit = 1000
    @State private var dueSoonDays = 3
    @State private var minOneDay = true
    @State private var appearance: AppAppearance = .system

    @State private var integrityReport: IntegrityReport?
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin tiệm cầm đồ") {
                    TextField("Tên tiệm", text: $shopName)
                    TextField("Số điện thoại", text: $shopPhone)
                        .keyboardType(.phonePad)
                    TextField("Địa chỉ", text: $shopAddress)
                }

                Section("Tính lãi & Cảnh báo") {
                    Picker("Làm tròn tiền lãi", selection: $roundUnit) {
                        Text("1.000 ₫").tag(1000)
                        Text("5.000 ₫").tag(5000)
                        Text("10.000 ₫").tag(10000)
                        Text("50.000 ₫").tag(50000)
                    }
                    Stepper("Cảnh báo sắp hạn: \(dueSoonDays) ngày", value: $dueSoonDays, in: 0...30)
                    Toggle("Tính tối thiểu 1 ngày lãi", isOn: $minOneDay)
                }

                Section("Giao diện") {
                    Picker("Chế độ màu", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Bảo mật & Toàn vẹn dữ liệu (SHA-256)") {
                    Button {
                        integrityReport = store.verifyIntegrity()
                    } label: {
                        Label("Kiểm tra toàn vẹn SHA-256", systemImage: "checkmark.shield.fill")
                    }

                    if let report = integrityReport {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: report.isValid ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(report.isValid ? LiquidTheme.emerald : LiquidTheme.rose)
                                Text(report.isValid ? "Dữ liệu toàn vẹn 100%" : "Phát hiện bất thường")
                                    .font(.subheadline.weight(.bold))
                            }
                            Text(report.message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("Bản ghi log: \(report.totalEntries) • Ảnh CCCD đã kiểm tra: \(report.filesChecked)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            ForEach(report.issues, id: \.self) { issue in
                                Text("• \(issue)")
                                    .font(.caption2)
                                    .foregroundStyle(LiquidTheme.rose)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                loadFromStore()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") { saveSettings() }
                }
            }
            .alert("Thông báo", isPresented: $showAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    private func loadFromStore() {
        let s = store.settings
        shopName = s.shopName
        shopPhone = s.shopPhone
        shopAddress = s.shopAddress
        roundUnit = s.roundUnit
        dueSoonDays = s.dueSoonDays
        minOneDay = s.minOneDay
        appearance = s.appearanceMode
    }

    private func saveSettings() {
        var updated = store.settings
        updated.shopName = shopName
        updated.shopPhone = shopPhone
        updated.shopAddress = shopAddress
        updated.roundUnit = roundUnit
        updated.dueSoonDays = dueSoonDays
        updated.minOneDay = minOneDay
        updated.appearanceMode = appearance

        do {
            try store.updateSettings(updated)
            dismiss()
        } catch {
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }
}
