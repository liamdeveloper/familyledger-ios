# Đặc tả: App quản lý tài chính gia đình (demo)

Ngày lập: 11/12/2026. Trạng thái: **chờ duyệt**.

## 1. Mục tiêu

- Dự án portfolio để ứng tuyển vị trí iOS remote cho công ty nước ngoài.
- Thể hiện: SwiftUI, Swift Concurrency, kiến trúc rõ ràng, test, CI, tài liệu tiếng Anh.
- Thời gian: 3 tuần (14/12/2026 đến 03/01/2027).

## 2. Phạm vi bản 1

Một người dùng. Dữ liệu được tổ chức sẵn theo "hộ gia đình" để thêm thành viên ở giai đoạn 2.

| Tính năng | Nội dung |
|---|---|
| Ví | Tạo, sửa, lưu trữ ví; số dư ban đầu và số dư hiện tại |
| Giao dịch | Thu/chi: số tiền, danh mục, ví, ngày, ghi chú; sửa, xoá, tìm theo tháng |
| Danh mục | Bộ mặc định và danh mục tự tạo; hai cấp cha–con, ẩn cha thì ẩn cả con |
| Báo cáo tháng | Tổng thu/chi, biểu đồ theo danh mục và theo ngày (Swift Charts) |
| Ngân sách | Hạn mức theo danh mục theo tháng, cảnh báo ở 80% và 100% |
| Giao dịch định kỳ | Ngày/tuần/tháng/năm, kèm thông báo nhắc trên máy |
| Khoá Face ID | Khoá khi mở lại app, dự phòng bằng mật mã máy |
| Tài khoản | Dùng ẩn danh ngay, sau đó liên kết email |

**Không làm ở bản 1:** chia sẻ gia đình, chuyển tiền giữa ví, sổ nợ, widget, quét hoá đơn, nhiều tiền tệ.

## 3. Kỹ thuật

- iOS 18 trở lên, Swift 6 (strict concurrency), SwiftUI.
- MVVM với `@Observable`, chia thư mục theo tính năng.
- Repository là protocol; Firebase nằm sau protocol để test bằng bản giả trong bộ nhớ.
- Firebase Auth và Firestore, cài bằng Swift Package Manager.
- Test bằng Swift Testing; CI bằng GitHub Actions.
- Giao diện dùng component chuẩn của iOS với bộ màu riêng (`Common/Theme.swift`) và thanh tab tự vẽ, hỗ trợ Dark Mode và Dynamic Type.

### Quyết định cần giữ từ đầu

1. **Tiền lưu bằng số nguyên** theo đơn vị nhỏ nhất, không dùng `Double`.
2. **Dữ liệu nằm dưới `households/{householdId}/...`**, kể cả khi mới có một thành viên.
3. **Ghi offline được:** giao diện không chờ server xác nhận. Cập nhật số dư bằng batch kèm `FieldValue.increment`, vì Firestore transaction không chạy khi mất mạng.
4. **Giao dịch định kỳ sinh trên máy** khi mở app, ID cố định theo quy tắc và ngày để không bị trùng. Không cần Cloud Functions.
5. **Security Rules** chỉ cho thành viên của hộ đọc/ghi, viết ngay từ tuần 1.

## 4. Lộ trình

| Tuần | Công việc | Kết quả |
|---|---|---|
| 1 (14–20/12) | Khung dự án, CI, Firebase, đăng nhập ẩn danh, ví, danh mục, giao dịch | Ghi được thu/chi, chạy offline |
| 2 (21–27/12) | Báo cáo, ngân sách, giao dịch định kỳ | Đủ nghiệp vụ |
| 3 (28/12–03/01) | Face ID, liên kết email, hoàn thiện UI, test, tách môi trường Firebase dev/prod, README, video demo | Sẵn sàng đưa vào CV |

**Tách môi trường Firebase (tuần 3, trước khi đưa app cho người khác dùng hoặc lên TestFlight):** project hiện tại là dev; tạo project prod riêng, mỗi build configuration dùng một `GoogleService-Info.plist` và bundle ID riêng; deploy rules và index từ `firebase/` lên cả hai bằng Firebase CLI. Không làm staging.

Nếu trễ, cắt theo thứ tự: liên kết email, thông báo nhắc, biểu đồ theo ngày.

## 5. Cách làm việc

- Claude lập kế hoạch từng task nhỏ, viết code và test; bạn review rồi commit.
- Code, commit, README bằng tiếng Anh; trao đổi bằng tiếng Việt.
- File `CLAUDE.md` ghi quy ước dự án, tạo cùng khung dự án.

## 6. Giả định cần bạn xác nhận

- Giao diện tiếng Anh (dùng String Catalog để thêm tiếng Việt sau).
- Một đơn vị tiền tệ, mặc định VND.
- Claude đề xuất thiết kế, không cần Figma.
- Tên tạm: **FamilyLedger**.

## 7. Việc bạn cần chuẩn bị

- Trỏ công cụ dòng lệnh sang Xcode: `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
- Tạo project trên [Firebase console](https://console.firebase.google.com), thêm app iOS và tải `GoogleService-Info.plist`.
- Một repository GitHub (cần cho CI).
