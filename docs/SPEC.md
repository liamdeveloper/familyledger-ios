# Đặc tả: App quản lý tài chính gia đình (demo)

Ngày lập: 11/12/2026. Trạng thái: **chờ duyệt**.

## 1. Mục tiêu

- Dự án portfolio để ứng tuyển vị trí iOS remote cho công ty nước ngoài.
- Thể hiện: SwiftUI, Swift Concurrency, kiến trúc rõ ràng, test, CI, tài liệu tiếng Anh.
- Thời gian: 3 sprint, từ 14/12/2026 đến khoảng 12/01/2027. Từ sprint 2, mỗi sprint dài 5 hoặc 7 ngày làm việc tính từ ngày bắt đầu, không theo tuần lịch (đổi ngày 23/12).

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
- Test bằng Swift Testing; CI bằng GitHub Actions. Mỗi task có test case kiểm tay, chạy trên iOS 18, 26, 27, màn hình thường và Pro Max, và iPhone Duo.
- Giao diện dùng component chuẩn của iOS với bộ màu riêng (`Common/Theme.swift`) và thanh tab tự vẽ, hỗ trợ Dark Mode và Dynamic Type.

### Quyết định cần giữ từ đầu

1. **Tiền lưu bằng số nguyên** theo đơn vị nhỏ nhất, không dùng `Double`.
2. **Dữ liệu nằm dưới `households/{householdId}/...`**, kể cả khi mới có một thành viên.
3. **Ghi offline được:** giao diện không chờ server xác nhận. Cập nhật số dư bằng batch kèm `FieldValue.increment`, vì Firestore transaction không chạy khi mất mạng.
4. **Giao dịch định kỳ sinh trên máy** khi mở app, ID cố định theo quy tắc và ngày để không bị trùng. Không cần Cloud Functions.
5. **Security Rules** chỉ cho thành viên của hộ đọc/ghi, viết ngay từ tuần 1.
6. **Dữ liệu trên Firestore dùng chung cho iOS và Android** (bản Android bằng Jetpack Compose làm sau). Không lưu thứ chỉ một nền tảng hiểu; mọi field, kiểu, ID và cách ghi được mô tả trong `docs/DATA-CONTRACT.md`; sau này chỉ thêm field, không đổi tên hay đổi kiểu.

## 4. Lộ trình

| Tuần | Công việc | Kết quả |
|---|---|---|
| 1 (14–20/12) | Khung dự án, CI, Firebase, đăng nhập ẩn danh, ví, danh mục, giao dịch | Ghi được thu/chi, chạy offline |
| 2 (23/12–04/01, 7 ngày làm việc và 2 ngày nghỉ) | Báo cáo, ngân sách, giao dịch định kỳ | Đủ nghiệp vụ |
| 3 (dự kiến 05/01–13/01, 7 ngày làm việc) | **Liên kết email (làm đầu tiên)**, Face ID, hoàn thiện UI, test, tách môi trường Firebase dev/prod, README, video demo | Sẵn sàng đưa vào CV |

**Tách môi trường Firebase (tuần 3, trước khi đưa app cho người khác dùng hoặc lên TestFlight):** project hiện tại là dev; tạo project prod riêng, mỗi build configuration dùng một `GoogleService-Info.plist` và bundle ID riêng; deploy rules và index từ `firebase/` lên cả hai bằng Firebase CLI. Không làm staging.

**Sau sprint 3** (user chọn 23/12):
- **So sánh nhiều tháng** trong tab Báo cáo: biểu đồ thu và chi của 6 tháng gần nhất, chênh lệch từng tháng, mức chi trung bình; bấm vào một tháng để mở báo cáo tháng đó. Không lưu thêm dữ liệu, chỉ thêm cách đọc giao dịch của nhiều tháng.

Nếu trễ, cắt theo thứ tự: thông báo nhắc, biểu đồ theo ngày. Liên kết email không còn nằm trong phần cắt sớm (user chọn 23/12), vì iOS và Android chỉ dùng chung dữ liệu khi có tài khoản email.

**Giai đoạn phát triển: chỉ lo dữ liệu tạo mới** (user chọn 23/12). App chưa có người dùng thật, nên không viết code chuyển đổi dữ liệu cũ và không test với ví, hộ đã tạo từ các bản trước. Dữ liệu thử cũ thì xoá. Khi bắt đầu làm liên kết email thì **xoá hết dữ liệu đã có từ trước** trên project dev rồi làm trên dữ liệu mới; không viết code gộp hay chuyển dữ liệu của tài khoản ẩn danh cũ. Xem lại điều này trước khi đưa app cho người khác dùng.

## 5. Cách làm việc

- Claude lập kế hoạch từng task nhỏ, viết code và test; bạn review. Mỗi task một branch tách từ `develop`, test xong mới mở PR vào `develop`.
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
