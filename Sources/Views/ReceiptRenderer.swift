// Swift 5.9+ | ReceiptRenderer.swift | iOS 17.0+ | QuanLyCamDo
import SwiftUI
import UIKit

@MainActor
enum ReceiptRenderer {
    static func renderPNGImage(
        contract: Contract,
        settings: AppSettings,
        calculation: InterestCalculation
    ) -> UIImage? {
        let view = ReceiptCardView(
            contract: contract,
            settings: settings,
            calculation: calculation
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3.0
        return renderer.uiImage
    }

    static func renderTemporaryPNGFile(
        contract: Contract,
        settings: AppSettings,
        calculation: InterestCalculation
    ) -> URL? {
        guard let image = renderPNGImage(contract: contract, settings: settings, calculation: calculation),
              let data = image.pngData() else {
            return nil
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("BienNhan_\(contract.ticketCode).png")
        do {
            try data.write(to: url, options: [.atomic])
            return url
        } catch {
            return nil
        }
    }
}

struct ReceiptCardView: View {
    let contract: Contract
    let settings: AppSettings
    let calculation: InterestCalculation

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 4) {
                Text(settings.shopName.isEmpty ? "TIỆM CẦM ĐỒ" : settings.shopName.uppercased())
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(.black)
                if !settings.shopAddress.isEmpty {
                    Text(settings.shopAddress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if !settings.shopPhone.isEmpty {
                    Text("ĐT: \(settings.shopPhone)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)

            Divider()

            HStack {
                Text("BIÊN NHẬN CẦM ĐỒ")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.black)
                Spacer()
                Text(contract.ticketCode)
                    .font(.headline.monospaced().weight(.bold))
                    .foregroundStyle(LiquidTheme.primaryAccent)
            }

            VStack(spacing: 6) {
                receiptRow("Khách hàng", contract.customerName)
                receiptRow("Số điện thoại", contract.phone)
                receiptRow("Số CCCD", contract.cccdNumber)
                receiptRow("Tài sản", "\(contract.itemName) (\(contract.itemCategory.displayName))")
                if !contract.licensePlate.isEmpty {
                    receiptRow("Biển số xe", contract.licensePlate)
                }
                if !contract.conditionNote.isEmpty {
                    receiptRow("Tình trạng", contract.conditionNote)
                }
                receiptRow("Ngày cầm", Formatters.date(contract.pawnDate))
                receiptRow("Trạng thái", contract.status.displayName)
            }

            Divider()

            VStack(spacing: 6) {
                receiptRow("Giá trị tài sản", Formatters.vnd(contract.collateralValue))
                receiptRow("Số tiền cầm (Gốc)", Formatters.vnd(contract.principal), bold: true)
                receiptRow("Đã đóng lãi", Formatters.vnd(contract.totalInterestPaid))
                if let paidUntil = contract.interestPaidUntil {
                    receiptRow("Đóng lãi đến", Formatters.date(paidUntil))
                }
                receiptRow("Lãi tạm tính (\(calculation.billedDays) ngày)", Formatters.vnd(calculation.unpaidInterest))
                receiptRow("Tổng tiền chuộc", Formatters.vnd(calculation.totalRedeemAmount), bold: true, accent: true)
            }

            Divider()

            HStack {
                Text("In lúc \(Formatters.dateTime(Date()))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("STT #\(contract.stt)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(22)
        .frame(width: 400)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private func receiptRow(_ label: String, _ value: String, bold: Bool = false, accent: Bool = false) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.gray)
            Spacer(minLength: 12)
            Text(value)
                .font(bold ? .subheadline.weight(.bold) : .caption.weight(.medium))
                .foregroundStyle(accent ? LiquidTheme.primaryAccent : .black)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        if let popover = controller.popoverPresentationController,
           let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootView = windowScene.windows.first?.rootViewController?.view {
            popover.sourceView = rootView
            popover.sourceRect = CGRect(x: rootView.bounds.midX, y: rootView.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
