# Checklist review code do Claude viết

Nguyên tắc: **không đọc đều tay mọi dòng.** Dồn thời gian vào nơi lỗi gây hậu quả lớn; phần còn lại kiểm bằng công cụ, test và chạy app.

## 0. Trước khi đọc code (~5 phút)

- [ ] Đọc báo cáo của Claude: đã làm gì, **khác kế hoạch ở đâu**, **giả định nào chưa kiểm chứng**.
- [ ] Xem danh sách file và số dòng: `git add -N . && git diff --stat` (rồi `git reset` các file mới nếu không muốn giữ intent-to-add).
- [ ] Có thay đổi nào **không được nhắc** trong báo cáo không? (file đổi định dạng, file ngoài phạm vi task)
- [ ] Chia file theo mức rủi ro (mục 1) trước khi mở file nào.

## 1. Phân loại rủi ro

| Mức | Loại code trong dự án này | Cách review |
|---|---|---|
| **Cao** | Dữ liệu ghi lên Firestore (tên field, đường dẫn), logic tiền và số dư, Security Rules, protocol/API public của `LedgerCore`, concurrency (`Sendable`, actor), cấu hình khởi động | Đọc **từng dòng**, chất vấn mọi giả định |
| **Vừa** | ViewModel, ánh xạ document ⇄ model, xử lý lỗi | Đọc luồng chính và nhánh lỗi; tin vào test nếu test tốt |
| **Thấp** | Layout SwiftUI, chuỗi trong String Catalog, bản giả in-memory, `Package.resolved`, code mẫu lặp lại | Lướt; kiểm bằng cách **chạy app** |

Câu hỏi để xếp mức: *"Nếu dòng này sai, mình phát hiện khi nào và sửa tốn bao nhiêu?"* Sai mà chỉ lộ ra trên dữ liệu thật của người dùng → mức cao.

## 2. Tự động hoá phần máy móc (~2 phút)

- [ ] `scripts/test.sh` xanh, build không cảnh báo.
- [ ] Tìm chỗ tắt kiểm tra của trình biên dịch:
  ```bash
  git diff | grep -nE "@unchecked|@preconcurrency|nonisolated\(unsafe\)|try\?|try!|as!|fatalError|// TODO"
  ```
  Mỗi kết quả phải có lý do chấp nhận được, ghi trong comment.
- [ ] Vi phạm quy ước trong `CLAUDE.md`: `import Firebase` ngoài `LedgerData`/App, `Double` cho tiền, `await` trước khi cập nhật UI khi ghi, chuỗi không qua String Catalog.
- [ ] Chạy `/code-review` trên diff để Claude tự soát lại với góc nhìn khác.

## 3. File mức cao: đọc từng dòng

- [ ] **Giả định về SDK/API:** dòng nào dựa vào hành vi của Firebase/iOS? Hỏi *"nguồn nào nói vậy, đã thử chưa?"*
- [ ] **Dữ liệu trên server:** tên field, kiểu dữ liệu, đường dẫn đúng `households/{hid}/...`. Đổi sau này sẽ cần di chuyển dữ liệu.
- [ ] **Ghi offline:** không `await` server, không transaction, số dư đổi bằng `increment` trong cùng batch.
- [ ] **Nhánh lỗi:** khi mất mạng, khi document thiếu field, khi gọi hai lần, điều gì xảy ra?
- [ ] **Concurrency:** `@unchecked Sendable` có thật sự an toàn không?
- [ ] **Actor reentrancy:** mọi state đọc trước `await` có thể đã thay đổi sau `await` (kể cả trên `@MainActor`). Hai lời gọi chồng nhau có chạy trùng việc không? Có test nào giữ một lời gọi ở giữa `await` để lời gọi thứ hai chen vào không?

## 4. Test: đọc như đặc tả

- [ ] Chỉ đọc **tên test và `#expect`**. Chúng có mô tả đúng hành vi mình muốn không?
- [ ] Code mức cao có test không? Lưu ý: test chạy trên bản giả **không** chứng minh code Firebase thật đúng.
- [ ] Bản giả có hành xử giống bản thật ở những điểm quan trọng không?
- [ ] Thử phá: sửa hỏng một dòng quan trọng (bỏ một `guard`, đảo dấu) rồi chạy test. Vẫn xanh nghĩa là test yếu.

## 5. File mức vừa/thấp: lướt có mục đích

- [ ] Có thêm tính năng, file, phụ thuộc ngoài task không?
- [ ] Có đổi tên/tách file mà mình chưa duyệt không?
- [ ] Đặt tên có dễ hiểu với người đọc lần đầu (nhà tuyển dụng) không?

## 6. Kiểm bằng hành vi, không bằng mắt (~5 phút)

- [ ] Chạy app trên simulator theo luồng của task.
- [ ] Kiểm dữ liệu trên Firestore console khi task có ghi dữ liệu.
- [ ] Với task liên quan offline: tắt mạng, thao tác, bật lại.

## 7. Sau review

- [ ] Lỗi Claude mắc mà có thể lặp lại → thêm một dòng vào `CLAUDE.md`.
- [ ] Câu hỏi "tại sao" chưa được trả lời rõ → hỏi lại trước khi commit.

## Yêu cầu Claude ở cuối mỗi task

Báo cáo gồm: kết quả build/test, **bản đồ review** (file nào mức cao/vừa/thấp và cần xem gì), những gì **đã kiểm chứng** và **chưa kiểm chứng**, khác biệt so với kế hoạch, commit message.

---

## Ví dụ: T4 (~750 dòng)

| Mức | File | Dòng |
|---|---|---|
| Cao | `FirestoreHouseholdRepository`, `FirestoreMapping`, `FirestorePath`, `SessionBootstrapper`, `LedgerFirebase`, `HouseholdRepository`, `FamilyLedgerApp` | ~205 |
| Vừa | `AppRootModel`, `FirebaseAuthService`, `Package.swift`, test (chỉ đọc tên + `#expect`) | ~235 |
| Thấp | `RootView`, `MainTabView`, `HouseholdDefaults`, bản giả in-memory, `.xcstrings`, `Package.resolved` | ~310 |

Điểm cần chất vấn trong T4: giả định cache Firestore nhớ "document không tồn tại" (`isFromCache`); `@unchecked Sendable` trên repository; code Firestore thật chưa có test; `Localizable.xcstrings` của Features bị đổi định dạng ngoài ý muốn.
