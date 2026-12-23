# Kế hoạch tuần 1 (14–20/12/2026)

Trạng thái: **chờ duyệt**. Dựa trên [SPEC.md](SPEC.md).

**Kết quả cuối tuần:** mở app là có tài khoản ẩn danh và một hộ gia đình; tạo được ví, danh mục, ghi thu/chi; số dư ví đúng; tắt mạng vẫn ghi được, bật lại thì đồng bộ. CI chạy test trên mỗi lần push.

## 1. Cấu trúc dự án

```
demo_money_management/
├── CLAUDE.md
├── project.yml                 # XcodeGen sinh ra FamilyLedger.xcodeproj (không commit .xcodeproj)
├── App/                        # target app mỏng: @main, ghép phụ thuộc, Info.plist, assets
├── Packages/FamilyLedgerKit/   # Swift package nội bộ, chứa gần hết code
│   ├── Sources/
│   │   ├── LedgerCore/         # model, Money, protocol repository, bản giả in-memory. Không import Firebase
│   │   ├── LedgerData/         # cài đặt Firestore/Auth của các protocol
│   │   └── LedgerFeatures/     # màn hình SwiftUI + ViewModel, chỉ phụ thuộc LedgerCore
│   └── Tests/
│       ├── LedgerCoreTests/
│       └── LedgerFeaturesTests/ # test ViewModel với repository giả
├── firebase/                   # firestore.rules, firestore.indexes.json, firebase.json
├── .github/workflows/ci.yml
└── docs/
```

**Vì sao chọn vậy**
- **XcodeGen thay vì tạo project bằng Xcode:** `project.yml` dễ đọc, dễ review, không xung đột file `.pbxproj`, và Claude sửa được bằng văn bản.
- **Package nội bộ tách 3 module:** ranh giới được trình biên dịch bảo vệ (`Features` không thể gọi Firebase trực tiếp). Đây là điểm dễ trình bày khi phỏng vấn.
- **Target app chỉ là "composition root":** tạo repository Firebase thật và tiêm vào `Features`.

## 2. Mô hình dữ liệu Firestore

```
users/{uid}                                  householdId
households/{hid}                             name, ownerId, memberIds[], currencyCode, createdAt
households/{hid}/wallets/{walletId}          name, icon, initialBalance, transactionsTotal, isArchived, createdAt
households/{hid}/categories/{categoryId}     name, kind (income|expense), icon, colorHex, isDefault, isArchived
households/{hid}/transactions/{txId}         amount, kind, walletId, categoryId, date, monthKey ("2026-12"),
                                             note, createdBy, createdAt, updatedAt, recurringRuleId?
```

- `amount`, `initialBalance`, `transactionsTotal`: `Int64` theo đơn vị nhỏ nhất (VND không có xu nên 1 = 1đ). `amount` luôn dương, chiều thu/chi do `kind` quyết định.
- Số dư ví = `initialBalance + transactionsTotal` (tính trong app, không lưu). `transactionsTotal` chỉ thay đổi bằng `increment`, nên sửa số dư ban đầu không đụng tới nó.
- `monthKey` để truy vấn theo tháng đơn giản và rẻ (một điều kiện bằng).
- Xoá danh mục/ví = lưu trữ (`isArchived`), không xoá thật, để giao dịch cũ vẫn hiển thị đúng.

**Cập nhật số dư (một batch, chạy được offline):**

| Thao tác | Batch |
|---|---|
| Tạo | ghi giao dịch + `increment(±amount)` vào `transactionsTotal` của ví |
| Sửa | ghi giao dịch + `increment(chênh lệch)`; đổi ví thì trừ ví cũ, cộng ví mới |
| Xoá | xoá giao dịch + `increment(đảo dấu)` |

Hàm tính "mức thay đổi số dư" là hàm thuần trong `Core`, test kỹ nhất.

## 3. Các task

**Tiến độ:** T0 xong một phần (còn Firebase project và Node/Firebase CLI). T1 xong (`961bddf`). T2 xong (`f2b6543`, CI xanh trên `macos-26-arm64`, Xcode 26.6). T3 xong (`f0cf9bd`): domain trong `LedgerCore`, giao dịch đặt tên `LedgerTransaction` để tránh trùng `SwiftUI.Transaction`. T4 xong (`60456ec`, checklist review ở `3d4db16`): Firebase 13.3.0 (ghim `exact`), `SessionBootstrapper` trong `LedgerCore` (ẩn danh → hộ + danh mục mặc định trong một batch), `LedgerFirebase.configure()` trong `LedgerData`, `RootView` theo trạng thái; Firestore đang dùng rule tạm `request.auth != null` dán trên console, T5 thay. Review T4 theo checklist đã làm. Ba việc code/docs còn dở của T4 đã xong (14/12, 47 test xanh, 0 cảnh báo; đã thử phá cả hai guard của `AppRootModel.start()`, test đều đỏ). Finding 2 chuyển sang T6. T5 xong (17/12): `firebase/firestore.rules`, `firestore.indexes.json` (`monthKey` tăng + `date` giảm), `firebase.json`; rules đã thử bằng Firestore emulator ngoài repo, user đã publish trên console (17/12); app thật chạy được với cả user cũ và user mới, Rules Playground chặn người lạ và cho chủ hộ đọc. Index tạo tay trên console, kiểm bằng query thật ở T6. T6 code xong (17/12, chưa commit): 3 repository Firestore, `AppDependencies`/`LedgerRepositories`, listener tự gắn lại một lần sau `waitForPendingWrites` khi bị `permission-denied`, target test `LedgerDataTests`; đọc/ghi offline đã thử bằng SDK thật. Đã kiểm bằng Firestore emulator với `firebase/firestore.rules` (17/12, bản sao repo ngoài dự án, Java 21 qua Homebrew): lần mở đầu listener bị từ chối rồi tự gắn lại; batch tạo hộ, ghi offline rồi đồng bộ, 20 lần sửa ví và 10 lần sửa giao dịch đều được rules chấp nhận; batch bị rules từ chối được rollback cả phần `increment`; hộ người khác bị chặn; sửa từ ngoài thì UI đổi ngay. Index đã kiểm trên project dev thật (17/12, simulator iPhone 17): truy vấn giao dịch theo tháng không báo lỗi index. **T6 xong (chưa commit).** Màn `LiveDataDebugView` (chỉ DEBUG) là tạm, xoá khi có màn hình thật ở T7–T9. **Lưu ý cho T9:** xoá cùng một giao dịch hai lần làm lệch số dư (đã tái hiện cả offline lẫn trên emulator: server cộng lại tiền lần hai), `update(_:replacing:)` với bản `old` cũ cũng vậy; phải chặn ở UI hoặc rules. T6–T10 làm liền trên branch `develop` (17/12, user đồng ý commit mỗi task một commit trên `develop`, không push, không merge vào `main`; user review sau). T7 xong: tab Ví (`WalletListView`/`WalletListModel`, `WalletEditorView`/`WalletEditorModel`), tổng số dư chỉ tính ví đang dùng, số dư ban đầu được âm (thẻ tín dụng), nhập tiền qua `MoneyInput` (nhận `1.250.000`, `1,250,000`, `1 250 000`); đã thử tạo/sửa/lưu trữ trên simulator với project dev. T8 xong: tab Settings có mục Danh mục (`CategoryListView`/`CategoryListModel`, `CategoryEditorView`/`CategoryEditorModel`), lọc thu/chi, lưu trữ/khôi phục; loại thu/chi không đổi được sau khi tạo (giao dịch lưu `kind` riêng); màn `LiveDataDebugView` chuyển vào mục Debug của Settings. Đã thử trên simulator. T9 xong: tab Giao dịch (`TransactionListView`/`TransactionListModel`, `TransactionEditorView`/`TransactionEditorModel`), chọn tháng, tổng thu/chi/chênh lệch, nhóm theo ngày (`TransactionDayGroup`), vuốt để xoá; form chọn loại, số tiền, danh mục (chỉ đúng loại, ẩn danh mục đã lưu trữ), ví, ngày, ghi chú. **Hai rủi ro T9 đã xử lý ở tầng UI:** xoá chỉ chạy với bản còn trong danh sách và gỡ dòng ngay, nên bấm hai lần không trừ tiền hai lần; sửa tính chênh lệch số dư theo bản đang lưu (`latestVersion`), không theo bản lúc mở form, và từ chối nếu giao dịch đã bị xoá. Đã thử phá hai guard này: 3 test đỏ. Còn lại: hai máy cùng offline sửa/xoá một giao dịch vẫn có thể lệch (bản 1 một người dùng, chấp nhận; có thể chặn thêm bằng rules `resource != null` khi xoá). `LiveDataDebugView` đã xoá. Đã thử thêm/sửa/xoá/chuyển tháng trên simulator, số dư ví khớp. T10 xong: công tắc "Firestore network" trong mục Debug của Settings (chỉ bản DEBUG; `NetworkControl` ở `LedgerCore`, `FirestoreNetworkControl` gọi `disableNetwork`/`enableNetwork`), checklist ở `docs/OFFLINE-CHECKLIST.md`. Đã chạy bước 1–5, 7–10 trên simulator (17/12): thêm ví, thêm/sửa/chuyển ví/xoá hai lần khi offline, UI và số dư đổi ngay, bật mạng lại số dư giữ nguyên, log không có lỗi ghi. Chưa chạy: bước 6 (danh mục), 11 (đối chiếu console), 12–13 (offline thật: tắt Wi-Fi Mac). Tiếp theo: user review T6–T10 trên `develop`, rồi tuần 2. **Lưu ý đã xử lý trong T6 (do rules mới):** (1) ở lần mở đầu, listener gắn trước khi server nhận batch tạo hộ sẽ bị `permission-denied` và dừng hẳn (emulator: 10/10 lần, bằng JS SDK), nên phải chờ ghi xong (ví dụ `waitForPendingWrites`) hoặc gắn lại listener, mà vẫn chạy được offline; (2) khi sửa ví/giao dịch chỉ ghi các field sửa được, **không ghi lại `createdAt`/`createdBy`**: `Timestamp` → `Date` → `Timestamp` lệch 1µs ở khoảng một nửa số lần, rules sẽ từ chối; (3) ví mới phải có `transactionsTotal == 0`; tiền ghi bằng số nguyên, không phải `Double`.

**Việc còn dở của T4 (trước khi commit):**
- [x] `InMemoryHouseholdRepository`: thêm bộ đếm `lookupCount` (spy, giống `signInCount`); test `startingAgainWhenReadyDoesNothing` thêm `#expect(households.lookupCount == 1)`. Lý do: xoá dòng `if case .ready = state { return }` trong `AppRootModel.start()` hiện không làm test nào đỏ.
- [x] Test hai lời gọi `start()` chồng nhau chỉ đăng nhập một lần và tạo một hộ (canh cờ `isStarting`). Bản giả auth cần tạm dừng được (test điều khiển lúc nào trả kết quả), nếu không lời gọi thứ hai không thực sự chen vào.
- [x] `docs/REVIEW-CHECKLIST.md`, mục concurrency: thêm quy tắc "Mọi state đọc trước `await` có thể đã thay đổi sau `await`" (actor reentrancy).
- [x] Finding 2 (gom tên field Firestore của hộ/danh mục vào `FirestorePath`): user chọn để sang T6.
- [x] User kiểm tra dữ liệu trên Firestore console (`users/{uid}`, `households/{id}` "My Household", 13 danh mục), rồi commit T4 bằng `git add -A` (trừ `CLAUDE.md` và `docs/REVIEW-CHECKLIST.md`, commit riêng).

**Học song song (chế độ tutor, phiên riêng):** ôn Model T3 xong (14/12: `Money`, `Identifier`, `Wallet`, `LedgerTransaction`, `BalanceDelta`, `MonthKey`). Buổi tới: cùng kiểu hỏi đáp cho `LedgerCore/Repositories`, `LedgerCore/Session` và `LedgerData`. Mục tiêu là nắm được bản đồ toàn dự án: mỗi tầng làm gì, dữ liệu đi qua những đâu, gặp lỗi thì đoán được nó nằm ở tầng nào.

Mỗi task là một lần review và một commit. Claude làm, chạy build/test, báo kết quả; bạn review rồi commit.

| # | Task | Xong khi |
|---|---|---|
| T0 | **Chuẩn bị** (bạn làm, xem mục 5) | `xcodebuild -version` chạy được |
| T1 | Khung dự án: `project.yml`, package 3 module, `.gitignore`, màn hình "Hello", `git init` | Build và chạy trên simulator; `xcodebuild test` pass với 1 test mẫu |
| T2 | CI: GitHub Actions build + test trên iOS Simulator | Workflow xanh trên GitHub |
| T3 | Domain trong `Core`: `Money` (định dạng VND), `Wallet`, `Category`, `Transaction`, `Household`, hàm tính số dư, protocol repository, bản giả in-memory | Test cho Money, định dạng, tính số dư pass |
| T4 | Firebase: thêm SDK qua SPM, cấu hình, đăng nhập ẩn danh, tạo hộ + danh mục mặc định ở lần mở đầu, bật cache offline | Mở app lần đầu thấy dữ liệu tạo trên Firestore console |
| T5 | Security Rules + chỉ mục; deploy bằng Firebase CLI | Rules chặn đọc hộ của người khác (thử bằng Rules Playground) |
| T6 | Repository Firestore: ánh xạ document, lắng nghe thay đổi bằng `AsyncStream`, ghi bằng batch; gom mọi tên field Firestore (kể cả của hộ/danh mục từ T4) vào `FirestorePath` | Test ánh xạ pass; dữ liệu cập nhật trên UI theo thời gian thực |
| T7 | Màn hình Ví: danh sách, tổng số dư, tạo/sửa, lưu trữ | Chạy được trên simulator, test ViewModel pass |
| T8 | Màn hình Danh mục: theo thu/chi, thêm/sửa, lưu trữ | Như trên |
| T9 | Giao dịch: danh sách theo tháng nhóm theo ngày, form thêm/sửa, xoá bằng vuốt | Như trên; số dư ví đúng sau tạo/sửa/xoá |
| T10 | Kiểm tra offline: tắt mạng, ghi, bật lại; sửa lỗi phát sinh | Checklist thủ công trong `docs/` đều đạt |

Điều hướng tạm cho tuần 1: `TabView` gồm **Giao dịch**, **Ví**, **Cài đặt** (danh mục nằm trong Cài đặt). Tab **Báo cáo** thêm ở tuần 2.

## 4. Quy ước kỹ thuật chính

- Swift 6 language mode, strict concurrency. ViewModel là `@MainActor @Observable`.
- Phụ thuộc truyền qua init (repository là `protocol ...: Sendable`); một `AppDependencies` đặt vào `Environment`.
- Firebase chỉ được import trong `Data` và target app.
- Test bằng Swift Testing (`import Testing`), không dùng XCTest trừ UI test.
- Khi chạy test, app không gọi `FirebaseApp.configure()`, nên CI không cần `GoogleService-Info.plist`.
- `GoogleService-Info.plist` không commit (repo công khai trên GitHub để nhà tuyển dụng xem).

## 5. Bạn cần làm trước (T0)

1. Trỏ công cụ dòng lệnh sang Xcode (hiện vẫn trỏ Command Line Tools):
   `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
2. Cho phép Claude cài XcodeGen: `brew install xcodegen`
3. Tạo project trên Firebase console: bật **Authentication > Anonymous** và **Firestore** (chế độ production, vùng `asia-southeast1`); thêm app iOS với bundle ID `com.<tên bạn>.familyledger`; tải `GoogleService-Info.plist` vào thư mục `App/`. Cần trước T4.
4. Tạo repository GitHub rỗng (public). Cần trước T2.
5. Cài Firebase CLI để deploy rules: máy đang có Node 16, CLI cần Node mới hơn (`nvm install --lts`, rồi `npm i -g firebase-tools`). Cần trước T5; nếu chưa có, dán rules bằng tay trên console cũng được.

## 6. Rủi ro

- **Runner GitHub có thể chưa có Xcode 27.2.** Khi đó CI dùng bản Xcode mới nhất có sẵn; `project.yml` không đặt yêu cầu cao hơn mức cần.
- **Firebase SDK và Swift 6 strict concurrency** có thể báo cảnh báo `Sendable`. Cách xử lý: `@preconcurrency import` chỉ trong module `Data`.
- **Sửa giao dịch khi offline trên nhiều máy** có thể lệch số dư. Bản 1 chỉ một người dùng nên chấp nhận; ghi chú lại cho giai đoạn 2.
