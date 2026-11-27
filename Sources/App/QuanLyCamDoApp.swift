// Swift 5.9+ | QuanLyCamDoApp.swift | iOS 17.0+ | QuanLyCamDo
import SwiftUI

@main
struct QuanLyCamDoApp: App {
    @State private var store = PawnStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .preferredColorScheme(preferredColorScheme)
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch store.settings.appearanceMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case create
    case manage
    case blacklist

    var id: String { rawValue }

    var title: String {
        switch self {
        case .create: return "Tạo phiếu"
        case .manage: return "Quản lý"
        case .blacklist: return "Danh sách đen"
        }
    }

    var icon: String {
        switch self {
        case .create: return "plus.rectangle.on.folder.fill"
        case .manage: return "tray.full.fill"
        case .blacklist: return "exclamationmark.shield.fill"
        }
    }
}

struct RootTabView: View {
    @Environment(PawnStore.self) private var store
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var selectedTab: AppTab = .manage
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .bottom) {
            AuroraBackground()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                Group {
                    switch selectedTab {
                    case .create:
                        CreateContractView(onContractCreated: {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                selectedTab = .manage
                            }
                        })
                    case .manage:
                        ManageContractsView()
                    case .blacklist:
                        BlacklistView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            floatingTabBar
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environment(store)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.settings.shopName.isEmpty ? "TIỆM CẦM ĐỒ" : store.settings.shopName)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(selectedTab.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                toggleAppearance()
            } label: {
                Image(systemName: isDarkActive ? "sun.max.fill" : "moon.stars.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isDarkActive ? LiquidTheme.amber : LiquidTheme.indigoDeep)
                    .frame(width: 38, height: 38)
                    .floatingGlassPill()
            }
            .accessibilityLabel("Đổi giao diện Sáng / Tối")

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .floatingGlassPill()
            }
            .accessibilityLabel("Cài đặt")
        }
    }

    private var floatingTabBar: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = (selectedTab == tab)
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.subheadline.weight(.semibold))
                        if isSelected {
                            Text(tab.title)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(isSelected ? .white : .primary)
                    .padding(.horizontal, isSelected ? 16 : 14)
                    .padding(.vertical, 11)
                    .frame(maxWidth: isSelected ? .infinity : nil)
                    .floatingGlassPill(isSelected: isSelected, accent: tab == .blacklist ? LiquidTheme.rose : LiquidTheme.primaryAccent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(systemColorScheme == .dark ? 0.18 : 0.65), lineWidth: 1)
                }
                .shadow(color: .black.opacity(systemColorScheme == .dark ? 0.35 : 0.12), radius: 14, y: 6)
        }
    }

    private var isDarkActive: Bool {
        switch store.settings.appearanceMode {
        case .dark: return true
        case .light: return false
        case .system: return systemColorScheme == .dark
        }
    }

    private func toggleAppearance() {
        var updated = store.settings
        updated.appearanceMode = isDarkActive ? .light : .dark
        try? store.updateSettings(updated)
    }
}
