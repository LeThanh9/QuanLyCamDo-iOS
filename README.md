# Quản Lý Cầm Đồ (iOS)

Ứng dụng quản lý tiệm cầm đồ viết bằng SwiftUI cho iOS 17.0+, thiết kế theo phong cách Liquid Glass.

## Cấu trúc dự án

- `Sources/` — Mã nguồn Swift (App, Models, Services, Views)
- `Resources/Info.plist` — Cấu hình ứng dụng và quyền Camera / Thư viện ảnh
- `Resources/Assets.xcassets/` — AppIcon (1024x1024) và tài nguyên
- `project.yml` — Đặc tả XcodeGen để sinh `QuanLyCamDo.xcodeproj`
- `.github/workflows/build-ipa.yml` — GitHub Actions build file `QuanLyCamDo-unsigned.ipa` trên `macos-latest`

## Build cục bộ (macOS + Xcode 15+)

```bash
brew install xcodegen
xcodegen generate
open QuanLyCamDo.xcodeproj
```

## Build tự động trên GitHub Actions

Workflow `.github/workflows/build-ipa.yml` tự động chạy khi push lên nhánh `main` hoặc kích hoạt thủ công (`workflow_dispatch`). File artifact đầu ra là `QuanLyCamDo-unsigned.ipa` (có thể cài đặt qua AltStore, Sideloadly hoặc TrollStore).
