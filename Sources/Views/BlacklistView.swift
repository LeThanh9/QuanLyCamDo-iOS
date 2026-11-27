// Swift 5.9+ | BlacklistView.swift | iOS 17.0+ | QuanLyCamDo
import SwiftUI

struct BlacklistView: View {
    @Environment(PawnStore.self) private var store

    @State private var searchQuery = ""
    @State private var showAddSheet = false
    @State private var entryToDelete: BlacklistEntry?
    @State private var errorMessage = ""
    @State private var showError = false

    private var entries: [BlacklistEntry] {
        store.searchBlacklist(searchQuery)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                headerBar
                searchField
                entriesList
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 100)
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $showAddSheet) {
            AddBlacklistSheet()
                .environment(store)
        }
        .alert("Xóa khỏi danh sách đen?", isPresented: Binding(
            get: { entryToDelete != nil },
            set: { if !$0 { entryToDelete = nil } }
        )) {
            Button("Xóa", role: .destructive) {
                if let entry = entryToDelete {
                    do {
                        try store.removeBlacklist(id: entry.id)
                    } catch {
                        errorMessage = error.localizedDescription
                        showError = true
                    }
                }
                entryToDelete = nil
            }
            Button("Hủy", role: .cancel) { entryToDelete = nil }
        } message: {
            Text("Khách hàng \(entryToDelete?.name ?? "") sẽ không còn bị cảnh báo khi tạo phiếu mới.")
        }
        .alert("Lỗi", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Danh sách đen (\(entries.count))")
                    .font(.headline.weight(.bold))
                Text("Tự động cảnh báo khi tạo phiếu trùng tên, SĐT hoặc CCCD")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showAddSheet = true
            } label: {
                Label("Thêm", systemImage: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .floatingGlassPill(isSelected: true, accent: LiquidTheme.rose)
            }
            .buttonStyle(.plain)
        }
        .glassCard(cornerRadius: 20, padding: 14, accentStrip: LiquidTheme.rose)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Tìm tên, CCCD, SĐT, lý do...", text: $searchQuery)
                .autocorrectionDisabled()
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .glassInput()
    }

    @ViewBuilder
    private var entriesList: some View {
        if entries.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.largeTitle)
                    .foregroundStyle(LiquidTheme.emerald)
                Text("Danh sách đen trống")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
            .glassCard()
        } else {
            LazyVStack(spacing: 12) {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.name.isEmpty ? "(Không rõ tên)" : entry.name)
                                    .font(.subheadline.weight(.bold))
                                HStack(spacing: 10) {
                                    if !entry.cccdNumber.isEmpty {
                                        Text("CCCD: \(entry.cccdNumber)")
                                    }
                                    if !entry.phone.isEmpty {
                                        Text("SĐT: \(entry.phone)")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                entryToDelete = entry
                            } label: {
                                Image(systemName: "trash")
                                    .font(.subheadline)
                                    .foregroundStyle(LiquidTheme.rose)
                                    .padding(8)
                                    .background(LiquidTheme.rose.opacity(0.12), in: Circle())
                            }
                            .buttonStyle(.plain)
                        }

                        if !entry.reason.isEmpty {
                            Text("Lý do: \(entry.reason)")
                                .font(.caption)
                                .foregroundStyle(.primary)
                        }

                        HStack {
                            Text("Thêm bởi: \(entry.addedBy)")
                            Spacer()
                            Text(Formatters.dateTime(entry.addedAt))
                        }
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    }
                    .glassCard(cornerRadius: 18, padding: 14, accentStrip: LiquidTheme.rose)
                }
            }
        }
    }
}

private struct AddBlacklistSheet: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var cccdNumber = ""
    @State private var phone = ""
    @State private var reason = ""
    @State private var addedBy = "nhân viên"
    @State private var errorMessage = ""
    @State private var showError = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin đối tượng") {
                    TextField("Họ và tên", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("Số CCCD", text: $cccdNumber)
                        .keyboardType(.numberPad)
                    TextField("Số điện thoại", text: $phone)
                        .keyboardType(.phonePad)
                }
                Section("Lý do cảnh báo") {
                    TextField("VD: Bùng lãi, giấy tờ giả...", text: $reason)
                    TextField("Người thêm", text: $addedBy)
                }
            }
            .navigationTitle("Thêm danh sách đen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        do {
                            try store.addBlacklist(
                                name: name,
                                cccdNumber: cccdNumber,
                                phone: phone,
                                reason: reason,
                                addedBy: addedBy
                            )
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                            showError = true
                        }
                    }
                }
            }
            .alert("Không thể thêm", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }
}
