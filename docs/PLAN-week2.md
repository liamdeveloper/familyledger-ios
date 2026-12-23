# Kế hoạch tuần 2 (21–27/12/2026)

Trạng thái: **đã duyệt (18/12/2026)**. Dựa trên [SPEC.md](SPEC.md) và [PLAN-week1.md](PLAN-week1.md).

**Kết quả cuối tuần:** có tab **Báo cáo** (tổng thu/chi tháng, biểu đồ theo danh mục và theo ngày), tab **Ngân sách** (hạn mức theo danh mục, áp dụng từ một tháng trở đi, cảnh báo 80% và 100% trong app và bằng thông báo máy), **giao dịch định kỳ** (ngày/tuần/tháng/năm) tự sinh khi mở app, không trùng khi hai máy hoặc khi ghi offline rồi đồng bộ lại, kèm thông báo nhắc 9:00 ngày đến hạn. Mọi thao tác ghi vẫn chạy offline. Dữ liệu Firestore được mô tả trong `docs/DATA-CONTRACT.md` và logic thuần có test vector JSON, để bản Android sau này dùng lại mà không phải đọc ngược code Swift.

## 1. Quyết định sản phẩm (user chọn 18/12)

| Chủ đề | Quyết định |
|---|---|
| Ngân sách lặp lại | **Áp dụng từ tháng X:** đặt hạn mức ở tháng 12 thì tháng 1, 2… dùng tiếp tới khi đổi. Đổi ở tháng 2 không làm thay đổi tháng 12 và tháng 1. Bỏ ngân sách cũng "từ tháng này trở đi". |
| Cảnh báo ngân sách | Trong app (thanh tiến độ xanh, cam ở ≥80%, đỏ ở ≥100%, badge trên tab) **và** thông báo máy khi vừa vượt ngưỡng, mỗi ngưỡng một lần mỗi tháng trên mỗi máy. |
| Điều hướng | 5 tab: **Giao dịch, Báo cáo, Ngân sách, Ví, Cài đặt**. Giao dịch định kỳ nằm trong Cài đặt (cạnh Danh mục). |
| Nhắc giao dịch định kỳ | 9:00 sáng ngày đến hạn, giờ cố định, không có cài đặt. Xin quyền thông báo khi tạo ngân sách hoặc quy tắc định kỳ đầu tiên, không xin lúc mở app. |

**Claude tự quyết (nói lại nếu muốn khác):**
- Báo cáo tính trên mọi ví, kể cả ví đã lưu trữ; không lọc theo ví; không so sánh nhiều tháng (SPEC chỉ yêu cầu báo cáo tháng).
- Ngân sách chỉ cho danh mục **chi**; không có "tổng ngân sách" toàn hộ.
- Định kỳ: chỉ "mỗi 1 ngày/tuần/tháng/năm" (không có "mỗi N tuần"). Ngày 29–31 hàng tháng rơi vào ngày cuối tháng nếu tháng ngắn hơn; 29/2 hàng năm rơi vào 28/2 năm không nhuận; mốc gốc không bị trôi (31/1 → 28/2 → 31/3).
- Giao dịch định kỳ **tự ghi** khi tới hạn (SPEC quyết định 4), bù cả các kỳ bị lỡ khi lâu không mở app. Sửa quy tắc chỉ ảnh hưởng các kỳ sau; giao dịch đã sinh là giao dịch thường, sửa/xoá tự do; xoá một giao dịch đã sinh thì nó **không** được sinh lại. Dừng quy tắc = lưu trữ (`isArchived`), không xoá thật.

## 2. Mô hình dữ liệu Firestore (thay đổi)

```
households/{hid}/budgets/{categoryId}_{monthKey}     categoryId, monthKey ("2026-12"), limit, isRemoved, updatedAt
households/{hid}/recurringRules/{ruleId}             amount, kind, walletId, categoryId, note,
                                                     frequency (daily|weekly|monthly|yearly),
                                                     startDay ("2026-12-21"), endDay?, lastOccurrence?,
                                                     isArchived, createdBy, createdAt, updatedAt
households/{hid}/transactions/{txId}                 + recurringRuleId?, occurrenceDay? ("2026-12-21")
```

**Báo cáo:** không thêm dữ liệu. Dùng lại `TransactionRepository.transactions(in:)` (truy vấn theo `monthKey`, index đã có), cộng dồn trong app. Một tháng của một hộ chỉ vài trăm giao dịch nên không cần lưu sẵn số tổng.

**Ngân sách:**
- ID cố định `{categoryId}_{monthKey}`, ghi bằng `setData` (tạo hoặc ghi đè). Mỗi lần đặt/sửa/bỏ ngân sách ở tháng M là một document cho tháng M. Hạn mức của tháng M = document có `monthKey` lớn nhất ≤ M của danh mục đó; nếu document đó có `isRemoved == true` thì tháng M không có ngân sách.
- `limit`: `Int64` đơn vị nhỏ nhất, > 0 (bỏ ngân sách thì `isRemoved = true`, giữ `limit` cũ).
- Không có `increment`, nên hai máy cùng sửa offline chỉ là "ghi sau thắng", không lệch số. Không xoá document (giữ lịch sử để tháng cũ vẫn đúng).
- Số đã chi = tổng giao dịch **chi** của danh mục trong tháng, tính trong app từ cùng luồng giao dịch theo tháng.

**Giao dịch định kỳ:**
- `startDay`, `endDay`, `lastOccurrence`, `occurrenceDay` là chuỗi `yyyy-MM-dd` (kiểu `DayKey` mới, giống `MonthKey`), không phải `Timestamp`: "ngày đến hạn" là ngày theo lịch, không phụ thuộc múi giờ, và so sánh chuỗi được trong Security Rules.
- Thứ trong tuần, ngày trong tháng, ngày trong năm đều lấy từ `startDay`.
- `lastOccurrence` là **con trỏ**: kỳ mới nhất đã sinh. Chỉ tăng, không giảm.
- Giao dịch sinh ra có ID cố định `{ruleId}_{yyyy-MM-dd}`, `date` = 12:00 trưa ngày đó (theo `Calendar.ledger`, để lệch múi giờ vài tiếng vẫn đúng ngày), `createdBy` = người đang dùng.
- **Một kỳ = một `WriteBatch`:** tạo giao dịch (ID cố định) + `increment` số dư ví (`BalanceDelta.changes(from: nil, to:)`) + đặt `lastOccurrence` của quy tắc = ngày đó. Không transaction, không `await` server.

### Chống sinh trùng (hai máy, hoặc ghi offline rồi đồng bộ)

Ba lớp, lớp sau bắt cái lớp trước bỏ sót:

1. **Trên máy:** chỉ sinh các ngày sau `lastOccurrence` đọc từ cache. Batch cập nhật cache ngay, nên lần chạy kế tiếp trên cùng máy không sinh lại. Bộ chạy có cờ `isRunning` để hai lần gọi chồng nhau (mở app + quay lại foreground) không chạy song song.
2. **ID cố định:** hai máy sinh cùng kỳ thì ghi vào cùng một document, không có hai giao dịch.
3. **Security Rules (lớp quyết định, vì `increment` của batch thứ hai vẫn cộng tiền lần nữa nếu batch được nhận):**
   - Tạo giao dịch có `recurringRuleId` chỉ được khi: ID đúng `{recurringRuleId}_{occurrenceDay}`; con trỏ của quy tắc **trên server trước batch** (`get`) nhỏ hơn `occurrenceDay` (hoặc chưa có); và **sau batch** (`getAfter`) bằng `occurrenceDay`.
   - `setData` lên document đã tồn tại bị tính là *update*: rule update hiện có đã chặn vì `createdAt` đổi. Thêm: không đổi `recurringRuleId`, `occurrenceDay`.
   - Quy tắc: `lastOccurrence` chỉ được tăng, và khi tăng thì giao dịch `{ruleId}_{lastOccurrence}` phải tồn tại sau batch (`existsAfter`).
   - Batch bị từ chối thì Firestore rollback **cả** phần `increment` và con trỏ (đã kiểm ở T6 trên emulator). Máy kia thấy số dư nhảy lên rồi về lại khi server trả lời; chấp nhận, có log.
   - Kết quả: máy B offline sinh 21–23/12 trong khi máy A đã sinh 21/12 → batch 21/12 của B bị từ chối, 22 và 23 được nhận, không trùng, số dư đúng. Giao dịch đã sinh rồi bị xoá cũng không bị máy cũ sinh lại (con trỏ trên server đã qua ngày đó).
   - Các batch của một máy đi lên server theo thứ tự, nên bù nhiều kỳ liên tiếp không tự chặn nhau.

### Security Rules và index

- `budgets`: đọc cho thành viên; tạo/sửa khi `isMemberAfterWrite`, `budgetId == categoryId + '_' + monthKey`, `monthKey` đúng dạng, `limit is int && limit > 0`, `isRemoved is bool`, `updatedAt is timestamp`; không xoá.
- `recurringRules`: đọc cho thành viên; tạo khi hợp lệ (`amount > 0`, `kind`, `frequency` trong 4 giá trị, `startDay` đúng dạng, `createdBy == uid`, chưa có `lastOccurrence`); sửa khi không đổi `createdBy`, `createdAt`, `startDay` sau khi đã sinh kỳ đầu, và điều kiện con trỏ ở trên; không xoá.
- `transactions`: thêm điều kiện ở trên cho giao dịch định kỳ; giao dịch thường không đổi.
- **Không cần index mới:** ngân sách và quy tắc định kỳ đọc cả collection (vài chục document), báo cáo dùng index `monthKey` + `date` đã có.
- Rules deploy bằng tay trên console (như tuần 1) hoặc bằng Firebase CLI nếu đã cài (xem mục 5).

## 3. Các task

**Tiến độ:** chưa bắt đầu. Trước T11 đã sửa 3 lỗi từ lượt test tay 21/12 (WAL-09, UI-02, UI-04 trong `MANUAL-TESTS.md`). Ngày 22/12 làm thêm: giao diện mới (sáng, tối), ví Cash mặc định, danh mục hai cấp (`parentId`), nút thông tin để sửa. T11 cần ghi `parentId` vào hợp đồng dữ liệu; T15 thêm kiểm tra kiểu `parentId` trong rules. Kế hoạch duyệt 18/12. Trước T11: user review T6–T10 trên `develop` (xem mục 6). Đã chạy lại các case cũ trên iOS 18.5, 27.2, xem bố cục trên iPhone Duo và sửa 3 lỗi nhỏ tìm được (kết quả ở cuối `MANUAL-TESTS.md`). Đã mở PR `develop` → `main` (#1, 22/12) và sửa 5 lỗi tìm thấy khi review, kèm test: lưu hai lần chỉ ghi một lần; sửa giao dịch mà không đổi ngày thì giữ nguyên `monthKey`; danh sách tự sang tháng mới và chuyển tới tháng của giao dịch vừa lưu; cờ lỗi tải được xoá khi tải lại, có nút thử lại khi chưa mở được form; chữ trên nút của các hộp thoại lỗi không còn trắng trên nền sáng. CI chuyển sang máy Intel (`macos-26-intel`) vì GitHub thiếu máy Apple silicon; chờ push để xem CI xanh. T11 cần ghi quy tắc `monthKey` này vào hợp đồng dữ liệu. Còn để ngỏ: sau khi đổi múi giờ, tiêu đề ngày vẫn theo múi giờ của máy nên có thể lệch tháng với danh sách.

Mỗi task một lần review, một commit (cách commit như T6–T10: hỏi lại user khi bắt đầu tuần). Claude làm, chạy build/test, báo kết quả kèm review map; bạn review rồi commit.

| # | Task | Xong khi |
|---|---|---|
| T11 | **Hợp đồng dữ liệu cho bản Android sau này** (xem mục 4b): `docs/DATA-CONTRACT.md` (tiếng Anh) mô tả mọi collection, field, kiểu, ID, cách ghi của dữ liệu tuần 1; `docs/DECISIONS.md` (tiếng Anh) ghi các quyết định và bẫy đã gặp; đổi `icon` của danh mục và ví từ tên SF Symbol sang mã trung lập (`"food"`, `"groceries"`…), bảng ánh xạ sang SF Symbol nằm trong `LedgerFeatures`; thư mục test vector `Tests/LedgerCoreTests/Vectors/` (JSON, nạp qua `Bundle.module`) với vector đầu tiên cho `BalanceDelta` và `MonthKey` | Test đọc vector pass; mã icon lạ hiện icon mặc định, không lỗi; dữ liệu cũ trên project dev xử lý xong (user xoá dữ liệu thử trên console, hoặc ánh xạ ngược tên SF Symbol cũ: chọn khi làm) |
| T12 | **Logic báo cáo trong `LedgerCore`:** `MonthlyReport` từ danh sách giao dịch: tổng thu, tổng chi, chênh lệch; theo danh mục (số tiền, tỉ lệ phần trăm số nguyên, sắp giảm dần, gộp phần nhỏ vào "Khác" nếu quá 6 mục); theo ngày (đủ mọi ngày trong tháng, ngày không có giao dịch = 0). Chuyển `MonthSummary` từ `LedgerFeatures` sang đây và dùng lại cho tab Giao dịch | Test: tháng rỗng, tháng 28/29/30/31 ngày, tỉ lệ cộng lại đúng 100, giao dịch ngày cuối tháng, chỉ dùng `Int64`; các ca này nằm trong vector JSON |
| T13 | **Tab Báo cáo:** `ReportView`/`ReportModel`, chọn tháng (dùng lại cách của tab Giao dịch), thẻ tổng thu/chi, biểu đồ tròn theo danh mục (Swift Charts `SectorMark`, chuyển chi/thu), biểu đồ cột theo ngày (`BarMark`), danh sách danh mục kèm số tiền; danh mục đã lưu trữ vẫn hiện tên. Thêm tab vào `AppTab` | Test `ReportModel` với bản giả; chạy simulator Dark Mode + Dynamic Type lớn |
| T14 | **Logic ngân sách trong `LedgerCore`:** model `Budget`, `BudgetResolver` (hạn mức hiệu lực của tháng M theo quy tắc "document mới nhất ≤ M"), `BudgetProgress` (đã chi, hạn mức, phần trăm, mức `normal`/`warning`/`exceeded`), `BudgetAlerts.newAlerts(progress:alreadySent:)` trả về các ngưỡng vừa vượt chưa báo; protocol `BudgetRepository` + bản giả in-memory | Test: đổi hạn mức ở giữa năm không ảnh hưởng tháng trước, bỏ rồi đặt lại, tháng trước khi có ngân sách, đúng 80% và đúng 100%, chi vượt rồi giảm (sửa/xoá giao dịch); các ca này nằm trong vector JSON |
| T15 | **Firestore ngân sách + rules:** `FirestoreBudgetRepository` (`liveDocuments`, `setData` trong `commitInBackground`), `FirestorePath.BudgetField`, ánh xạ, rules `budgets`. Đưa test rules vào repo: `firebase/tests/` (Node, `@firebase/rules-unit-testing`, chạy trên emulator), gồm cả các ca đã thử tay ở T5/T6. Kèm (nếu user đồng ý) guard tồn từ tuần 1: `allow delete` giao dịch chỉ khi `resource != null` | Test ánh xạ; `firebase/tests` pass trên emulator (cho phép/chặn); `DATA-CONTRACT.md` có `budgets`; user publish rules |
| T16 | **Tab Ngân sách:** `BudgetListView`/`BudgetListModel` theo tháng (thanh tiến độ, màu theo mức, còn lại/vượt bao nhiêu), thêm/sửa/bỏ (`BudgetEditorView`/`BudgetEditorModel`, chỉ danh mục chi đang dùng, nhập tiền bằng `MoneyInput`), badge trên tab = số ngân sách vượt 100% tháng này | Test ViewModel; thử trên simulator, kể cả offline bằng công tắc Debug |
| T17 | **Cảnh báo ngân sách bằng thông báo máy:** protocol `LocalNotifier` trong `LedgerCore` (xin quyền, lên lịch, huỷ theo ID), cài đặt bằng `UserNotifications` trong `LedgerFeatures` (không phải Firebase), hiện banner cả khi app đang mở; `BudgetMonitor` theo dõi giao dịch tháng hiện tại + ngân sách, gửi thông báo khi `BudgetAlerts` báo ngưỡng mới; nhớ "đã báo" theo `(danh mục, tháng, ngưỡng)` trong `UserDefaults`. Vượt ngưỡng do bất kỳ nguồn nào (form, giao dịch định kỳ, máy khác) đều được báo | Test với notifier giả: báo một lần, không báo lại sau khi khởi động lại, không báo khi giảm; thử trên simulator |
| T18 | **Logic giao dịch định kỳ trong `LedgerCore`:** `DayKey`, model `RecurringRule` (`Frequency`), `RecurrenceSchedule.occurrences(of:after:through:)`, `RecurringMaterializer.pendingOccurrences(rules:today:)` (bỏ quy tắc đã lưu trữ, sau `endDay`, chưa tới `startDay`), `LedgerTransaction` thêm `recurrence` (ruleId + ngày), hàm tạo giao dịch và ID `{ruleId}_{yyyy-MM-dd}`; protocol `RecurringRuleRepository` (luồng quy tắc, thêm/sửa/lưu trữ, `recordOccurrence`) + bản giả | Test kỹ nhất tuần: 31/1 → 28/2 (29/2 năm nhuận) → 31/3; 29/2 hàng năm; hàng tuần qua năm mới; `startDay` ở tương lai; `endDay`; bù nhiều kỳ; không sinh lại ngày ≤ `lastOccurrence`; hôm nay đúng ngày đến hạn; các ca này và định dạng ID nằm trong vector JSON |
| T19 | **Firestore giao dịch định kỳ + rules chống trùng:** `FirestoreRecurringRuleRepository`, field mới trong `FirestorePath`, ánh xạ (`editableFirestoreData` của quy tắc **không** chứa `lastOccurrence`, `createdAt`, `createdBy`; của giao dịch không đụng `recurringRuleId`/`occurrenceDay`), `recordOccurrence` = một batch (giao dịch + `increment` + con trỏ). Rules ở mục 2 | Test ánh xạ; emulator: hai client cùng sinh một kỳ → một giao dịch, số dư cộng một lần; client offline sinh 3 kỳ trong khi client kia đã sinh kỳ đầu → nhận 2; sinh lại kỳ đã xoá → bị chặn; sửa giao dịch đã sinh vẫn được. Các ca này là test trong `firebase/tests`; `DATA-CONTRACT.md` có `recurringRules` và quy tắc chống trùng |
| T20 | **Bộ chạy sinh giao dịch:** `RecurringRunner` (`@MainActor`, `LedgerFeatures`) chạy khi phiên sẵn sàng và mỗi lần app về foreground (`scenePhase == .active`); đọc quy tắc từ luồng (cache), sinh từng kỳ theo thứ tự ngày, `now` truyền vào để test | Test với bản giả: chạy hai lần chỉ sinh một lần, hai lời gọi chồng nhau, tiếp tục từ `lastOccurrence`, quy tắc lưu trữ bị bỏ qua; simulator: đổi ngày máy → giao dịch xuất hiện, số dư đúng |
| T21 | **Màn hình giao dịch định kỳ:** Cài đặt → "Recurring", danh sách (kỳ tới, tần suất, số tiền), form thêm/sửa (loại, số tiền, danh mục, ví, ghi chú, tần suất, ngày bắt đầu, ngày kết thúc tuỳ chọn), lưu trữ/khôi phục; giao dịch đã sinh có biểu tượng lặp trong tab Giao dịch | Test ViewModel; thử trên simulator |
| T22 | **Nhắc giao dịch định kỳ:** `ReminderPlanner` thuần trong `LedgerCore`: các kỳ sắp tới lúc 9:00, tối đa 60 thông báo tổng (iOS giữ tối đa 64), gần nhất trước; `ReminderSync` thay toàn bộ thông báo nhắc mỗi khi quy tắc đổi hoặc app về foreground; dùng `LocalNotifier` của T17 | Test planner (vector JSON) (giới hạn 60, quy tắc hằng ngày + hàng năm, đã qua 9:00 hôm nay); simulator: danh sách thông báo đang chờ đúng (log) |
| T23 | **Kiểm tra cuối tuần:** thêm bước ngân sách và định kỳ vào `docs/OFFLINE-CHECKLIST.md`, chạy cả checklist (kể cả bước tồn của tuần 1), sửa lỗi phát sinh | Checklist đạt; CI xanh |

Nếu trễ, cắt theo thứ tự (SPEC): T22 (nhắc), biểu đồ theo ngày trong T13, rồi phần thông báo máy của T17 (giữ cảnh báo trong app).

## 4. Quy ước kỹ thuật (bổ sung cho tuần 1)

- Logic thuần (báo cáo, ngân sách, lịch định kỳ, kế hoạch nhắc) nằm trong `LedgerCore`, có unit test, không phụ thuộc SwiftUI/Firebase. Ngày "hôm nay" và `Calendar` luôn truyền vào (mặc định `.now`, `.ledger`), không gọi `Date()` bên trong.
- Phần trăm và tỉ lệ tính bằng số nguyên trên `Int64`; chỉ đổi sang `Double` trong view để vẽ thanh tiến độ/biểu đồ.
- Ghi offline như tuần 1: một `WriteBatch`, `commitInBackground`, không `await` server, không transaction; số dư chỉ đổi bằng `FieldValue.increment` trong cùng batch với giao dịch.
- `editableFirestoreData` không bao giờ chứa field chỉ ghi lúc tạo (`createdAt`, `createdBy`) hay field do hệ thống quản lý (`lastOccurrence`, `transactionsTotal`).
- Mọi tên field mới vào `FirestorePath`; mọi chuỗi giao diện và nội dung thông báo qua `Localizable.xcstrings`.
- `UserNotifications` chỉ dùng trong `LedgerFeatures` sau protocol `LocalNotifier`; test dùng bản giả, không gọi `UNUserNotificationCenter`.
- Swift Charts dùng thẳng trong `LedgerFeatures` (framework hệ thống, không phải phụ thuộc mới).
- Rules mới phải có test trong `firebase/tests/` và chạy trên Firestore emulator (Java 21 đã cài từ T6) trước khi user publish. Chưa có Node thì tạm thử bằng bản sao ngoài repo như T6, đưa test vào repo ở tuần 3.

## 4b. Chuẩn bị cho bản Android (Jetpack Compose) sau này

Bản Android sẽ dùng chung Firebase project và dữ liệu. Thứ cần giữ chung là **hợp đồng dữ liệu**, không phải code Swift; Android hiểu khác iOS một chút là hai app ghi hỏng dữ liệu của nhau. Không dùng Kotlin Multiplatform: phần iOS đã viết bằng Swift.

- **`docs/DATA-CONTRACT.md`** (tiếng Anh, nguồn sự thật cho cả hai app): đường dẫn, tên field, kiểu (tiền là số nguyên 64-bit, `Long` bên Kotlin; `monthKey` `"2026-12"`; `DayKey` `"2026-12-21"`; enum lưu bằng chuỗi), quy ước ID (`{categoryId}_{monthKey}`, `{ruleId}_{yyyy-MM-dd}`: sai một ký tự là cơ chế chống trùng hỏng), cách ghi (một batch, `increment`, không ghi lại `createdAt`/`createdBy`, ví mới `transactionsTotal = 0`, giao dịch định kỳ `date` 12:00 trưa), field nào chỉ ghi lúc tạo, field nào hệ thống quản lý. **Task nào đổi dữ liệu Firestore thì cập nhật file này trong cùng commit.**
- **Test vector JSON** cho logic thuần của `LedgerCore` (đầu vào → kết quả mong đợi): số dư, báo cáo, ngân sách, lịch định kỳ và ID, kế hoạch nhắc. Test Swift đọc chúng ngay bây giờ; test Kotlin sau này đọc đúng các file đó. Bộ vector chính là đặc tả, khỏi mô tả thuật toán bằng lời. Ca nào quan trọng với dữ liệu dùng chung thì viết vào vector, không chỉ viết trong test Swift.
- **Test Security Rules trong repo** (`firebase/tests/`): rules bảo vệ dữ liệu cho cả hai app, nên test phải chạy lại được khi Android bắt đầu ghi.
- **Không lưu giá trị chỉ iOS hiểu vào Firestore:** `icon` dùng mã trung lập (T11), mỗi nền tảng tự ánh xạ. Áp dụng cho mọi field mới.
- **`docs/DECISIONS.md`** (tiếng Anh): quyết định và bẫy đã gặp, ví dụ luôn dùng lịch Gregorian (lịch Phật giáo lưu năm 2569), `Timestamp` lệch 1µs khi đổi qua lại, lần mở đầu listener bị `permission-denied` rồi gắn lại, xoá một giao dịch hai lần làm lệch số dư, chống sinh trùng giao dịch định kỳ.
- Chuỗi giao diện giữ key ổn định trong `Localizable.xcstrings` để chuyển sang `strings.xml`. Khi tách Firebase dev/prod ở tuần 3, tính sẵn chỗ cho app Android (package name, `google-services.json`).

## 5. Bạn cần làm trước

1. **Review T6–T10** trên `develop` (5 commit `f404802..607d938`) theo `docs/REVIEW-CHECKLIST.md`, trước khi bắt đầu T12, để sửa gì thì sửa trước khi chồng thêm code.
2. **Publish rules** trên Firebase console sau T15 và sau T19 (Claude báo khi tới lúc).
3. **T11 đổi mã icon:** dữ liệu thử trên project dev đang lưu tên SF Symbol. Hoặc bạn xoá dữ liệu thử trên console (Claude chỉ cách), hoặc giữ và app ánh xạ ngược; chọn khi làm T11.
4. **Node mới + Firebase CLI** (tồn từ T0): `nvm install --lts`, rồi `npm i -g firebase-tools`. **Cần trước T15** để chạy test rules trong repo (`firebase/tests`), và cho tuần 3 khi tách project dev/prod. Publish rules vẫn dán tay trên console được.
5. Khi app xin quyền thông báo trên simulator: bấm Allow.

## 6. Việc tồn từ tuần 1

- [ ] User review T6–T10 trên `develop` (đã commit, chưa review).
- [ ] `docs/OFFLINE-CHECKLIST.md`: bước 6 (danh mục khi offline), 11 (đối chiếu `transactionsTotal` trên console), 12–13 (offline thật: tắt Wi-Fi Mac, mở lại app; cài mới khi offline). Chạy ở T23 hoặc sớm hơn.
- [ ] T0: Firebase CLI / Node mới (mục 5, cần trước T15 và cho tuần 3).
- [ ] Rủi ro đã biết: hai máy cùng offline sửa/xoá một giao dịch có thể lệch số dư. Tuỳ chọn ở T15: rules chỉ cho xoá khi `resource != null` (chặn trường hợp xoá hai lần; không chặn được hai lần sửa).

## 7. Rủi ro

- **Rules dùng `get`/`getAfter`/`existsAfter` cho giao dịch định kỳ:** mỗi lần ghi tốn thêm lượt đọc tính phí và rules phức tạp hơn. Chấp nhận vì đây là lớp duy nhất ngăn cộng số dư hai lần; phải thử trên emulator trước khi publish.
- **Số dư nhảy rồi về khi batch trùng bị từ chối:** máy offline lâu sẽ thấy giao dịch/số dư trùng trong lúc chờ server. Hết khi có mạng; ghi log.
- **Luồng đọc từ cache cũ ngay khi mở app** có thể làm bộ chạy sinh kỳ mà máy khác đã sinh. Rules chặn; nếu thấy phiền có thể chờ snapshot đầu tiên từ server (có hạn giờ) trước khi chạy.
- **Giới hạn 64 thông báo đang chờ của iOS:** chỉ lên lịch 60 kỳ gần nhất, làm mới mỗi lần app về foreground; người không mở app lâu sẽ hết nhắc.
- **Múi giờ:** `DayKey` theo lịch của máy; hai máy ở hai múi giờ khác nhau có thể sinh kỳ hôm nay lệch vài tiếng. Bản 1 một người dùng, chấp nhận.
- **Hợp đồng dữ liệu lệch với code:** `DATA-CONTRACT.md` chỉ đúng nếu được cập nhật cùng commit; review map của mỗi task có Firestore phải nhắc file này. Vector JSON giúp bắt lệch phần logic.
- **Thông báo ngân sách gửi trên từng máy:** hai máy có thể cùng báo một ngưỡng. Chấp nhận ở bản 1.
- **Đổi ngày giờ trên simulator để thử định kỳ** có thể làm Firebase Auth/Firestore báo lỗi chứng chỉ; thử bằng test với `now` giả là chính, simulator chỉ thử một lần.
