# Kế hoạch tuần 2 (sprint 2: 23/12/2026–5/1/2027)

Trạng thái: duyệt lần đầu 18/12/2026; chia lại task ngày 23/12; **sprint bắt đầu 23/12**. Dựa trên [SPEC.md](SPEC.md) và [PLAN-week1.md](PLAN-week1.md).

**"Tuần" ở đây là một sprint, không phải tuần lịch** (user chọn 23/12): mỗi sprint dài 5 hoặc 7 ngày làm việc, tính từ ngày bắt đầu, không tính thứ bảy và chủ nhật. Sprint 2 lấy **7 ngày**, dự kiến ban đầu là 23, 24, 25, 28, 29, 30, 31/12. Ngày 29/12 user lùi lịch 2 ngày làm việc vì việc riêng, và ngày 1/1 nghỉ, nên sprint hết ngày **5/1/2027**. Sprint 3 dự kiến từ 6/1 tới 14/1.

**Kết quả cuối sprint:** có tab **Báo cáo** (tổng thu/chi tháng, biểu đồ theo danh mục và theo ngày), tab **Ngân sách** (hạn mức theo danh mục, áp dụng từ một tháng trở đi, cảnh báo 80% và 100% trong app và bằng thông báo máy), **giao dịch định kỳ** (ngày/tuần/tháng/năm) tự sinh khi mở app, không trùng khi hai máy hoặc khi ghi offline rồi đồng bộ lại, kèm thông báo nhắc 9:00 ngày đến hạn. Mọi thao tác ghi vẫn chạy offline. Dữ liệu Firestore được mô tả trong `docs/DATA-CONTRACT.md` và logic thuần có test vector JSON, để bản Android sau này dùng lại mà không phải đọc ngược code Swift.

## 1. Quyết định sản phẩm (user chọn 18/12)

| Chủ đề | Quyết định |
|---|---|
| Ngân sách lặp lại | **Áp dụng từ tháng X:** đặt hạn mức ở tháng 12 thì tháng 1, 2… dùng tiếp tới khi đổi. Đổi ở tháng 2 không làm thay đổi tháng 12 và tháng 1. Bỏ ngân sách cũng "từ tháng này trở đi". |
| Cảnh báo ngân sách | Trong app (thanh tiến độ xanh, cam ở ≥80%, đỏ ở ≥100%, badge trên tab) **và** thông báo máy khi vừa vượt ngưỡng, mỗi ngưỡng một lần mỗi tháng trên mỗi máy. |
| Điều hướng | 5 tab: **Giao dịch, Báo cáo, Ngân sách, Ví, Cài đặt**. Giao dịch định kỳ nằm trong Cài đặt (cạnh Danh mục). |
| Nhắc giao dịch định kỳ | 9:00 sáng ngày đến hạn, giờ cố định, không có cài đặt. Xin quyền thông báo khi tạo ngân sách hoặc quy tắc định kỳ đầu tiên, không xin lúc mở app. |

**Claude tự quyết (nói lại nếu muốn khác):**
- Báo cáo tính trên mọi ví, kể cả ví đã lưu trữ; không lọc theo ví; không so sánh nhiều tháng (làm sau sprint 3, xem mục 4 của SPEC).
- Ngân sách chỉ cho danh mục **chi**; không có "tổng ngân sách" toàn hộ. Danh mục bị ẩn mà đang có ngân sách thì vẫn hiện, chỉ không chọn được cho ngân sách mới.
- Định kỳ: chỉ "mỗi 1 ngày/tuần/tháng/năm" (không có "mỗi N tuần"). Ngày 29–31 hàng tháng rơi vào ngày cuối tháng nếu tháng ngắn hơn; 29/2 hàng năm rơi vào 28/2 năm không nhuận; mốc gốc không bị trôi (31/1 → 28/2 → 31/3).
- Giao dịch định kỳ **tự ghi** khi tới hạn (SPEC quyết định 4), bù cả các kỳ bị lỡ khi lâu không mở app. Sửa quy tắc chỉ ảnh hưởng các kỳ sau; giao dịch đã sinh là giao dịch thường, sửa/xoá tự do; xoá một giao dịch đã sinh thì nó **không** được sinh lại. Dừng quy tắc = `isArchived`, không xoá thật.

**User chốt 23/12 (khi lập plan T14):**
- **Danh mục cha–con:** báo cáo và ngân sách của danh mục cha **gồm cả danh mục con**. Biểu đồ tròn chỉ vẽ cấp trên cùng, vì các con mặc định cùng màu với cha. Chuyển danh mục con sang cha khác thì báo cáo tháng cũ cũng đổi theo.
- Trong báo cáo, tiền ghi thẳng vào danh mục cha là một dòng riêng "No Subcategory" ở cuối các con; dòng con chỉ hiện số tiền, không có phần trăm.
- Mỗi tab (Giao dịch, Báo cáo, Ngân sách) giữ tháng đang xem riêng.

**User chốt 25/12 (khi lập plan T16):**
- Đặt được ngân sách cho danh mục cha, cho con, hoặc cả hai; một khoản chi ở con tính vào cả hai. Hai hạn mức độc lập, app không so chúng với nhau.
- Sửa hoặc bỏ ngân sách ở một tháng khi tháng sau đó đã có thay đổi riêng: thay đổi của tháng sau giữ nguyên, form ghi rõ khoảng tháng áp dụng.
- Danh sách thụt danh mục con vào dưới cha. Chỉ con có ngân sách thì cha vẫn hiện, ghi "No limit".

**User chốt 29/12 (khi lập plan T19):**
- **Dừng quy tắc là dừng hẳn**, có hỏi lại, muốn chạy tiếp thì tạo quy tắc mới. Nếu cho bật lại, app sẽ ghi bù mọi kỳ trong lúc dừng.
- **Ngày bắt đầu từ hôm nay trở đi**, để tạo quy tắc không ghi ngay một loạt giao dịch cũ.
- Ví hoặc danh mục của quy tắc bị ẩn thì vẫn ghi tiếp; ẩn chỉ là không hiện để chọn. Danh sách quy tắc hiện tên như bình thường.
- **Sau kỳ đầu thì khoá tần suất và ngày bắt đầu**; số tiền, ví, danh mục, ghi chú, ngày kết thúc vẫn sửa được. Đổi từ tháng sang ngày sẽ làm app ghi bù một loạt kỳ.
- Quy tắc đã dừng hoặc đã qua ngày kết thúc nằm ở mục **Ended** cuối danh sách, mờ, chỉ để xem.
- Xin quyền thông báo cho quy tắc định kỳ để T22, khi có thông báo nhắc thật.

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
- ID cố định `{categoryId}_{monthKey}`, ghi bằng `setData` với `merge: true` (tạo hoặc sửa, giữ nguyên field mà app khác thêm). Mỗi lần đặt/sửa/bỏ ngân sách ở tháng M là một document cho tháng M. Hạn mức của tháng M = document có `monthKey` lớn nhất ≤ M của danh mục đó; nếu document đó có `isRemoved == true` thì tháng M không có ngân sách.
- `limit`: `Int64` đơn vị nhỏ nhất, > 0 (bỏ ngân sách thì `isRemoved = true`, giữ `limit` cũ).
- Không có `increment`, nên hai máy cùng sửa offline chỉ là "ghi sau thắng", không lệch số. Không xoá document (giữ lịch sử để tháng cũ vẫn đúng).
- Số đã chi = tổng giao dịch **chi** của danh mục (và các danh mục con, nếu là cha) trong tháng, tính trong app từ cùng luồng giao dịch theo tháng.

**Giao dịch định kỳ:**
- `startDay`, `endDay`, `lastOccurrence`, `occurrenceDay` là chuỗi `yyyy-MM-dd` (kiểu `DayKey` mới, giống `MonthKey`), không phải `Timestamp`: "ngày đến hạn" là ngày theo lịch, không phụ thuộc múi giờ, và so sánh chuỗi được trong Security Rules.
- Thứ trong tuần, ngày trong tháng, ngày trong năm đều lấy từ `startDay`.
- `lastOccurrence` là **con trỏ**: kỳ mới nhất đã sinh. Chỉ tăng, không giảm.
- Giao dịch sinh ra có ID cố định `{ruleId}_{yyyy-MM-dd}`, `date` = 12:00 trưa ngày đó (theo `Calendar.ledger`, để lệch múi giờ vài tiếng vẫn đúng ngày), `createdBy` = người đang dùng.
- **Một kỳ = một `WriteBatch`:** tạo giao dịch (ID cố định) + `increment` số dư ví (`BalanceDelta.changes(from: nil, to:)`) + đặt `lastOccurrence` của quy tắc = ngày đó. Không transaction, không `await` server.

### Chống sinh trùng (hai máy, hoặc ghi offline rồi đồng bộ)

Ba lớp, lớp sau bắt cái lớp trước bỏ sót:

1. **Trên máy:** chỉ sinh các ngày sau `lastOccurrence` đọc từ cache. Batch cập nhật cache ngay, nên lần chạy kế tiếp trên cùng máy không sinh lại. Bộ chạy không có `await` ở giữa nên hai lần gọi chồng nhau (mở app + quay lại foreground) không chạy song song, và nó nhớ ngày đã ghi trong lần mở app này, phòng khi bản cũ của quy tắc tới muộn hoặc server từ chối.
2. **ID cố định:** hai máy sinh cùng kỳ thì ghi vào cùng một document, không có hai giao dịch.
3. **Security Rules (lớp quyết định, vì `increment` của batch thứ hai vẫn cộng tiền lần nữa nếu batch được nhận):**
   - Tạo giao dịch có `recurringRuleId` chỉ được khi: ID đúng `{recurringRuleId}_{occurrenceDay}`; con trỏ của quy tắc **trên server trước batch** (`get`) nhỏ hơn `occurrenceDay` (hoặc chưa có); và **sau batch** (`getAfter`) bằng `occurrenceDay`.
   - `setData` lên document đã tồn tại bị tính là *update*: rule update hiện có đã chặn vì `createdAt` đổi. Thêm: không đổi `recurringRuleId`, `occurrenceDay`. So sánh bằng `data.get(field, null)`, không dùng `isUnchanged`: giao dịch thường không có hai field này, đọc field thiếu làm rule lỗi và chặn luôn việc sửa giao dịch thường.
   - Quy tắc: `lastOccurrence` chỉ được tăng, và khi tăng thì giao dịch `{ruleId}_{lastOccurrence}` phải tồn tại sau batch (`existsAfter`).
   - Batch bị từ chối thì Firestore rollback **cả** phần `increment` và con trỏ (đã kiểm ở T6 trên emulator). Máy kia thấy số dư nhảy lên rồi về lại khi server trả lời; chấp nhận, có log.
   - Kết quả: máy B offline sinh 21–23/12 trong khi máy A đã sinh 21/12 → batch 21/12 của B bị từ chối, 22 và 23 được nhận, không trùng, số dư đúng. Giao dịch đã sinh rồi bị xoá cũng không bị máy cũ sinh lại (con trỏ trên server đã qua ngày đó).
   - Các batch của một máy đi lên server theo thứ tự, nên bù nhiều kỳ liên tiếp không tự chặn nhau.

### Security Rules và index

- `budgets`: đọc cho thành viên; tạo/sửa khi `isMemberAfterWrite`, `budgetId == categoryId + '_' + monthKey`, `monthKey` đúng dạng, `limit is int && limit > 0`, `isRemoved is bool`, `updatedAt is timestamp`; không xoá.
- `recurringRules`: đọc cho thành viên; tạo khi hợp lệ (`amount > 0`, `kind`, `frequency` trong 4 giá trị, `startDay` đúng dạng, `createdBy == uid`, chưa có `lastOccurrence`); sửa khi không đổi `createdBy`, `createdAt`, `startDay` sau khi đã sinh kỳ đầu, và điều kiện con trỏ ở trên; không xoá.
- `categories`: `parentId` nếu có thì phải là chuỗi (T13, đã có).
- `transactions`: chỉ xoá được khi giao dịch còn tồn tại (T13, đã có); thêm điều kiện ở trên cho giao dịch định kỳ; giao dịch thường không đổi.
- **Không cần index mới:** ngân sách và quy tắc định kỳ đọc cả collection (vài chục document), báo cáo dùng index `monthKey` + `date` đã có.
- Rules deploy bằng tay trên console (như tuần 1) hoặc bằng Firebase CLI nếu đã cài (xem mục 5).

## 3. Các task

**Tiến độ:** T11 đã merge vào `develop` (PR #2); test case kiểm tay đạt trên 4 máy, còn iPhone 17 Pro Max (26), iPhone 18 Pro Max (27) và iPhone Duo (gồm ICO-15) user chuyển sang T23. T12 (PR #4) và phần sửa danh mục cha trong form danh mục (PR #5) đã merge vào `develop`. T13 (PR #6) đã merge vào `develop`: `scripts/test-rules.sh`, test cho mọi rule và hai thay đổi rules (`parentId` phải là chuỗi, chỉ xoá giao dịch khi còn tồn tại; user đã publish 23/12); case RUL-01…13 đạt trên 3 máy (iOS 18, 26, 27), màn hình lớn và Duo để T23. T14 tách làm hai PR (user chọn 23/12). T14a (PR #7) đã merge vào `develop`: tab Báo cáo với tổng thu, chi, chênh lệch; case REP-01…18 chạy trên 3 máy (REP-13 chỉ có test tự động), REP-19 để T23. T14b (PR #8) đã merge vào `develop`: `MonthlyReport` và vector `monthly-report.json`, chuyển chi/thu, biểu đồ tròn, danh sách danh mục mở được danh mục con; kèm test cho guard dữ liệu đến muộn của T14a và chạy lại LCH-07; case REP-20…39 đạt trên 3 máy thường và iPhone 18 Pro Max (27), REP-40 để T23. Để riêng, chưa làm: báo lỗi khi luồng dữ liệu hỏng sau khi số đã hiện (tab Báo cáo và Giao dịch). Lỗi có từ trước, tìm thấy và sửa 24/12 trên nhánh `fix/status-bar-ios27`: trên iOS 27.2 thanh trạng thái có lúc chuyển đen trên nền xanh; case STB-01…09 đạt trên iPhone 16 (18), iPhone 17 (26, 27) và iPhone 18 Pro Max (27), các máy còn lại và Duo (STB-10) để T23 (PR #10, đã merge vào `develop`). T15 (PR #11) đã merge vào `develop`: tổng theo ngày trong `MonthlyReport`, vector `days` trong `monthly-report.json`, biểu đồ cột trên biểu đồ tròn; case REP-41…53 đạt trên iPhone 16 (18), iPhone 17 (26) và iPhone 18 Pro Max (27), các máy còn lại và Duo (REP-54) để T23. T16 tách làm hai PR (user chọn 25/12). T16a (PR #12) đã merge vào `develop`: `Budget`, `BudgetResolver` với vector `budget-limits.json`, rules `budgets` (user đã publish 25/12), tab Ngân sách và form thêm; nút + và dòng form của tab Giao dịch chuyển sang `Common/`; nhãn trên thanh tab giữ cỡ mặc định vì năm tab không còn chỗ. Case BUD-01…19 và 21 đạt trên iPhone 16 (18), iPhone 17 Pro Max (26) và iPhone 17 (27), BUD-20 trên iPhone SE; các máy còn lại và Duo (BUD-22) để T23. T16b (PR #13) đã merge vào `develop`: bấm vào dòng để sửa, bỏ từ tháng đang xem trở đi (có hỏi lại), đặt lại bằng form thêm; rules và cấu trúc dữ liệu không đổi. Case BUD-23…40 và BUD-42…45 (sau review: hỏi lại trước khi bỏ, và câu trong form khi tháng sau đã bỏ ngân sách) đạt trên iPhone 16 (18), iPhone 17 Pro Max (26) và iPhone 17 (27); các máy còn lại và Duo (BUD-41) để T23. T17 (PR #15) đã merge vào `develop`: thanh tiến độ, số đã chi và còn lại ở mỗi ngân sách, badge trên tab; `SpendingProgress` chuyển sang `LedgerCore`, thêm `MonthlyBudgets` với vector `budget-progress.json`, và `CurrentBudgetsModel` theo dõi tháng này cho badge (T18 dùng lại); khi review đã sửa một chỗ trong model này có thể tính chi tiêu tháng cũ cho tháng vừa sang; dữ liệu lưu và rules không đổi. Case BUD-46…67 đạt trên iPhone 16 Pro Max (18), iPhone 17 (26, 27); các máy còn lại và Duo (BUD-68) để T23. T18 (PR #16) đã merge vào `develop`: `LocalNotifier` (T22 dùng lại) với bản thật `SystemNotifier`, `BudgetAlertLog` và `BudgetMonitor`; iOS hỏi quyền sau khi lưu ngân sách và form đã đóng; bấm thông báo thì mở tab Ngân sách ở tháng này; "đã báo" lưu trong `UserDefaults` theo hộ; dữ liệu Firestore và rules không đổi. Case NTF-01…25 đạt trên iPhone 16 (18), iPhone 17 (26) và iPhone 18 Pro Max (27); các máy còn lại và Duo (NTF-26) để T23. T19 tách làm hai PR (user chọn 29/12). T19a (PR #17) đã merge vào `develop`: Settings → Recurring có danh sách quy tắc với kỳ tới và form thêm; chưa ghi giao dịch nào. Rules mới đã publish 29/12. 29 test case RCR và 17 case cũ đạt trên iPhone 16 (18.5), iPhone 17 Pro Max (26.3) và iPhone 17 (27.2); 4 máy còn lại để T23. T19b (PR #18) đã merge vào `develop` ngày 30/12: bấm vào quy tắc để sửa, khoá tần suất và ngày bắt đầu sau kỳ đầu, nút "Stop Repeating" có hỏi lại; sửa chỉ ghi field đã đổi; ngày kết thúc gợi ý đổi theo tần suất và ngày bắt đầu (từ review T19a). Rules không đổi. Case RCR-31…56 và 45 case cũ đạt trên iPhone 16 (18.5), iPhone 17 Pro Max (26.3) và iPhone 17 (27.2); 4 máy còn lại (RCR-57) để T23. T20 chờ review (PR #19): app tự ghi giao dịch tới hạn, kể cả các ngày lỡ, khi mở app, khi quay lại và lúc qua nửa đêm; mỗi kỳ là một batch có ID cố định nên không ghi trùng; dòng tự ghi có biểu tượng lặp. Rules không đổi. Case RCR-58…82 và các case cũ đạt trên iPhone 16 Pro Max (18.5), iPhone 17 (26.3) và iPhone 17 (27.2); 4 máy còn lại (RCR-83) để T23. Khi kiểm thử thấy SDK có thể gửi một lần ghi hai lần và làm lệch số dư, kể cả với giao dịch thường: chưa sửa, làm trong T21 (user chọn 31/12). Tuần 1, giao diện mới, danh mục hai cấp và các lỗi tìm thấy khi review đã vào `main` qua PR #1 (23/12). Sprint 2 bắt đầu 23/12.

**Sửa ngoài task (26/12):** user dùng thử PR #13 và thấy xoá quá dễ bấm nhầm, nên app hỏi lại ở cả hai chỗ: bỏ ngân sách (trong T16b) và xoá giao dịch (PR #14). Cả hai đã merge vào `develop` ngày 27/12. Case TXN-19, 20, 27…31 đạt trên iPhone 16 (18), iPhone 17 Pro Max (26) và iPhone 17 (27); các máy còn lại và Duo để T23.

**Cách chia:** mỗi task là **một màn hình hoặc một tính năng trọn vẹn** (logic, Firestore, rules, giao diện, test đi cùng nhau), xong là thử được ngay trên simulator. T11–T13 là phần nền, không có màn hình mới. Số task cũ (bản 18/12) không còn đúng: số nào cũng tra theo bảng này.

| Nhóm | Task | Kết quả nhìn thấy | Cỡ | Cần trước |
|---|---|---|---|---|
| Nền | T11 Mã icon trung lập | Icon hiện như cũ | Nhỏ | |
| | T12 Hợp đồng dữ liệu và test vector | Tài liệu, test | Nhỏ | T11 |
| | T13 Test Security Rules trong repo | Lệnh chạy test rules | Vừa | Node, Firebase CLI |
| Báo cáo | T14a Tab Báo cáo: tổng thu, chi của tháng | Tab mới | Vừa | T12 |
| | T14b Báo cáo theo danh mục | Biểu đồ tròn, danh sách | Lớn | T14a |
| | T15 Biểu đồ theo ngày | Thêm một biểu đồ | Nhỏ | T14b |
| Ngân sách | T16a Đặt ngân sách | Tab mới, form thêm | Lớn | T13, T14b |
| | T16b Sửa và bỏ ngân sách | Form sửa | Vừa | T16a |
| | T17 Tiến độ ngân sách | Thanh màu, badge | Vừa | T16b |
| | T18 Thông báo vượt ngân sách | Thông báo máy | Vừa | T17 |
| Định kỳ | T19a Quy tắc định kỳ: danh sách, form thêm | Danh sách, form trong Cài đặt | Lớn | T13 |
| | T19b Sửa và dừng quy tắc | Form sửa | Vừa | T19a |
| | T20 Tự ghi giao dịch tới hạn | Giao dịch tự xuất hiện | Vừa | T19b |
| | T21 Chống sinh trùng giữa hai máy | Hai simulator, không trùng | Vừa | T20 |
| | T22 Nhắc giao dịch định kỳ | Thông báo 9:00 | Vừa | T18, T19b |
| Kết | T23 Kiểm tra cuối sprint | Checklist đạt | Vừa | Tất cả |

Cỡ ước theo commit tuần 1, tính cả test: nhỏ dưới 300 dòng, vừa 300–600, lớn 600–1.000 (T7 là 733, T9 là 1.047). Task lớn mà vượt 1.000 dòng thì Claude dừng lại, đề xuất tách tiếp.

**Quy trình của mỗi task** (user yêu cầu 23/12). Code xong chưa phải là xong task:
0. **Tạo branch** của task từ `develop` mới nhất, ví dụ `feature/T14-monthly-report`.
1. **Code** kèm test tự động cho logic, ánh xạ và view model.
2. **Viết đầy đủ test case** của task vào `docs/MANUAL-TESTS.md` (Anh–Việt): luồng chính, nhập sai, giá trị biên, màn trống và lỗi tải, offline, sáng/tối, cỡ chữ lớn nhất, và các màn cũ bị ảnh hưởng. Mục "Thử" của mỗi task bên dưới chỉ là phần tối thiểu.
3. **Claude chạy hết các case đó sau khi code xong**, trên 3 máy của task ở mục 3b. Có lỗi thì sửa rồi chạy lại case đó trên cả 3 máy. Đủ 7 máy thì để T23.
4. **Ghi kết quả** vào `MANUAL-TESTS.md`. Case nào không chạy được trên máy nào thì ghi rõ lý do, không ghi Pass.
5. **Báo cáo** kèm kết quả theo từng máy và review map.
6. **Claude commit, push và mở PR vào `develop`** khi mọi thứ ở trên đã xong. User review trên GitHub, CI xanh thì user merge bằng "Squash and merge", để mỗi task là một commit trên `develop`.

**Khi có lỗi:** task chưa merge thì bỏ branch, quay lại `develop` là xong. Task đã merge thì tạo PR revert đúng commit của task đó. Không reset `develop`. Lưu ý: Security Rules đã publish và dữ liệu trên Firestore **không** quay lại theo git, phải publish lại rules từ `develop`.

**Lịch dự kiến** (7 ngày làm việc; T19 làm hai ngày và 1/1 nghỉ nên phần sau đã lùi):

| Ngày | Task |
|---|---|
| Thứ tư 23/12 | T11, T12 |
| Thứ năm 24/12 | T13, T14 |
| Thứ sáu 25/12 | T15, T16 |
| Thứ hai 28/12 | T17, T18 |
| Thứ ba 29/12, thứ tư 30/12 | T19 (user có việc riêng; T19b merge ngày 30/12) |
| Thứ tư 30/12, thứ năm 31/12 | T20 (code và kiểm thử 30/12, review 31/12) |
| Thứ sáu 1/1 | Nghỉ |
| Thứ hai 4/1 | T21 |
| Thứ ba 5/1 | T22, T23 |

Xong mỗi nhóm thì có thể mở PR `develop` → `main`. Task sau cần task trước (cột "Cần trước") thì chờ task trước merge vào `develop` rồi mới tạo branch.

**Nếu trễ, cắt theo thứ tự:** T22, T15, T18. Không cắt T21 nếu đã làm T20.

### 3b. Máy phải test

| iOS | Màn hình thường | Màn hình lớn |
|---|---|---|
| 18.5 | iPhone 16 | iPhone 16 Pro Max |
| 26.3 | iPhone 17 | iPhone 17 Pro Max |
| 27.2 | iPhone 17 | iPhone 18 Pro Max |
| 27.2 | **iPhone Duo:** gập, mở một nửa, mở hẳn; gập/mở khi đang ở giữa thao tác | |

- **Test tự động** (`scripts/test.sh` với `SIMULATOR_ID`) chạy trên cả ba bản iOS, ở mọi task.
- **Test case kiểm tay** (user đổi 24/12): mỗi task chạy trên **3 máy, mỗi bản iOS một máy: 2 máy màn hình thường và 1 máy Pro Max**. Máy Pro Max xoay vòng qua ba bản iOS theo thứ tự làm task:

  | Task | iOS 18.5 | iOS 26.3 | iOS 27.2 |
  |---|---|---|---|
  | T15, T18, T21 | iPhone 16 | iPhone 17 | **iPhone 18 Pro Max** |
  | T16, T19, T22 | iPhone 16 | **iPhone 17 Pro Max** | iPhone 17 |
  | T17, T20 | **iPhone 16 Pro Max** | iPhone 17 | iPhone 17 |

  Nếu cắt hoặc đổi thứ tự task thì task làm tiếp theo lấy lượt kế tiếp. Các máy Pro Max còn lại và iPhone Duo để cuối sprint: **T23 chạy mọi case trên cả 7 máy**. Case chỉ dành cho Duo vẫn viết cùng task, ghi là để T23. Ngoại lệ duy nhất là **T12**, vì chỉ có tài liệu và file test. T14b (PR #8) đã chạy trên 3 máy thường và thêm iPhone 18 Pro Max.
- **T13** đổi rules trên server: test rules trên emulator, rồi chạy các case thêm/sửa/xoá trong app trên 3 máy của task.
- **Chỉ test với dữ liệu tạo mới** (user chọn 23/12): mỗi lượt bắt đầu từ bản cài mới, tạo ví và giao dịch rồi test trên đó. Không test ví, hộ tạo từ các bản trước (ví dụ WAL-01).
- **T21** cần hai máy cùng hộ: nhân bản từng máy trong bảng bằng `simctl clone`.

### Nền

#### T11. Mã icon trung lập
- **Làm:** `icon` của ví và danh mục lưu mã trung lập (`"food"`, `"cash"`…) thay cho tên SF Symbol. Bảng ánh xạ sang SF Symbol nằm trong `LedgerFeatures`; mã lạ hiện icon mặc định. Sửa `HouseholdDefaults`, hai danh sách icon trong form, bảng màu ví trong `CategoryIcon`, và mọi chỗ gọi `Image(systemName:)` với icon đã lưu (`CategoryIcon`, `IconPicker`, `TransactionEditorView`).
- **Thử:** hộ mới có đủ icon như trước; tạo, sửa ví và danh mục, đổi icon.
- **Test:** mọi mã đều có SF Symbol, không trùng mã; mã lạ ra icon mặc định; mọi icon mặc định đều nằm trong bảng.
- **Review kỹ:** danh sách mã, vì đổi sau này là phải di chuyển dữ liệu.
- **Đã chốt 23/12:** không viết code đọc tên cũ, không test ví và danh mục đã tạo từ trước. Xoá dữ liệu thử trên console.

#### T12. Hợp đồng dữ liệu và test vector
- **Làm:** `docs/DATA-CONTRACT.md` và `docs/DECISIONS.md` (tiếng Anh, nội dung ở mục 4b) cho dữ liệu hiện có, gồm hai điểm mới từ 22–23/12: `parentId` của danh mục (tối đa hai cấp, thiếu field là cấp trên cùng, dữ liệu sai thì coi như cấp trên cùng) và `monthKey` chỉ ghi lại khi đổi ngày. Đưa vào cả bảng "Những chỗ hai bản dễ lệch nhau" ở mục 4b, và bộ ví, danh mục mặc định dưới dạng JSON kèm test. Vector JSON đầu tiên cho `BalanceDelta`, `MonthKey` và `CategoryTree` trong `Tests/LedgerCoreTests/Vectors/` (thêm `resources` cho target test trong `Package.swift`).
- **Thử:** không có gì trên simulator. Đọc tài liệu, chạy test.
- **Review kỹ:** đối chiếu tên field với `FirestorePath` và `firestore.rules`.

#### T13. Test Security Rules trong repo
- **Làm:** `firebase/tests/` (Node, `@firebase/rules-unit-testing`, chạy trên emulator) cho rules hiện có, gồm các ca đã thử tay ở T5/T6. Thêm vào rules: `parentId` nếu có thì phải là chuỗi. User đồng ý 23/12: chỉ cho xoá giao dịch khi `resource != null` (chặn xoá hai lần làm lệch số dư). Chưa đưa vào CI.
- **Thử:** `scripts/test-rules.sh` chạy hết test; publish rules rồi mở app, thêm/sửa/xoá vẫn chạy.
- **Review kỹ:** `firestore.rules`; mỗi rule có ca cho phép và ca chặn.
- **Cần:** Node 24 trở lên, Firebase CLI và Java 25 (đã cài 23/12).

### Báo cáo

#### T14. Tab Báo cáo: tổng và theo danh mục
- **Tách hai PR** (user chọn 23/12, vì ước gần 1.000 dòng): **T14a** là tab, chọn tháng, thẻ tổng và phần dùng chung tách khỏi tab Giao dịch; **T14b** là `MonthlyReport`, chuyển chi/thu, biểu đồ tròn, danh sách danh mục và vector JSON.
- **Làm:**
  - `MonthlyReport` trong `LedgerCore`: tổng thu, chi, chênh lệch; theo danh mục cha (gồm cả danh mục con), sắp giảm dần, tỉ lệ phần trăm nguyên cộng lại đúng 100; quá 6 mục thì gộp phần nhỏ trên biểu đồ (nhãn không trùng danh mục có sẵn "Other Expenses").
  - `ReportView`/`ReportModel`: chọn tháng, thẻ tổng, chuyển chi/thu, biểu đồ tròn (`SectorMark`), danh sách danh mục; bấm danh mục cha để mở danh mục con.
  - Dùng lại, không viết lại: chuyển `MonthSummary` sang `LedgerCore`; tách thanh chọn tháng và cách tự sang tháng mới (`followCurrentMonth`) khỏi tab Giao dịch để hai tab dùng chung.
  - Thêm tab vào `AppTab`.
- **Thử:** số trên Báo cáo khớp tab Giao dịch cùng tháng; danh mục cha bằng tổng các con cộng phần ghi thẳng vào cha; danh mục ẩn vẫn hiện tên; tháng trống; tháng chỉ có thu.
- **Test:** vector JSON cho tháng rỗng, tỉ lệ cộng đúng 100, cha–con, `parentId` sai, số tiền rất lớn không tràn.
- **Review kỹ:** cách cộng cha–con và làm tròn. Tab Giao dịch không đổi hành vi sau khi tách phần dùng chung.

#### T15. Biểu đồ theo ngày
- **Làm:** thêm phần theo ngày vào `MonthlyReport` (đủ mọi ngày, ngày trống bằng 0) và biểu đồ cột (`BarMark`) trong tab Báo cáo.
- **Thử:** tháng 28, 30, 31 ngày; bật chi/thu; cỡ chữ lớn; VoiceOver đọc được.
- **Test:** tổng các cột luôn bằng tổng của tháng, kể cả giao dịch có ngày rơi ra ngoài tháng sau khi đổi múi giờ (tính vào ngày đầu hoặc cuối tháng).

### Ngân sách

#### T16. Đặt ngân sách
- **Tách hai PR** (user chọn 25/12, vì ước khoảng 1.350 dòng): **T16a** là dữ liệu, rules, tab và form thêm; **T16b** là sửa, bỏ, đặt lại. Cả hai chạy trên cùng ba máy ở mục 3b.
- **Làm:**
  - `Budget`, `BudgetResolver` (hạn mức của tháng M là document mới nhất ≤ M), `BudgetRepository` với bản giả và bản Firestore, thêm vào `LedgerRepositories`; rules `budgets` kèm test.
  - Tab Ngân sách theo tháng: danh sách danh mục và hạn mức; form thêm, sửa, bỏ "từ tháng này trở đi". Chỉ danh mục chi, chọn được cả cha lẫn con (dùng lại `CategoryPicker`). Chưa có số đã chi.
  - Đây là tab thứ năm: kiểm `LedgerTabBar` tự vẽ, nhãn không bị cắt; xem thêm trên iPhone SE vì đó là màn hẹp nhất.
- **Thử:** đặt ở tháng 12, sang tháng 1 thấy tự áp dụng; đổi ở tháng 2, tháng 12 và 1 giữ nguyên; bỏ rồi đặt lại; tắt mạng vẫn đặt được.
- **Test:** các ca trên bằng vector JSON; ánh xạ; view model; rules.
- **Review kỹ:** ID `{categoryId}_{monthKey}`, `BudgetResolver`, rules. **Publish rules trước khi thử app**, nếu không mọi lần đọc `budgets` đều bị từ chối.

#### T17. Tiến độ ngân sách
- **Làm:** mỗi dòng có thanh tiến độ, đã chi, còn lại hoặc vượt bao nhiêu; badge trên tab là số ngân sách từ 100% trở lên của tháng này (`LedgerTabBar` tự vẽ nên phải tự vẽ badge). Số đã chi của danh mục cha gồm cả danh mục con. Mở rộng `SpendingProgress` đang có (ngưỡng 80/100, màu xanh, cam, đỏ) và chuyển sang `LedgerCore`, không viết bộ ngưỡng thứ hai.
- **Thử:** thêm chi để qua 80% rồi 100%; xoá bớt thì màu lùi lại; chi ở danh mục con làm tăng cả cha; badge đổi ngay khi đang ở tab khác.
- **Test:** đúng 80% và 100%, 79,9% không làm tròn lên, cha–con, giao dịch thu không tính.
- **Review kỹ:** cách tính số đã chi. Thanh ở đầu tab Giao dịch không đổi.

#### T18. Thông báo vượt ngân sách
- **Làm:** protocol `LocalNotifier` trong `LedgerCore` (xin quyền, gửi ngay, nhận cú bấm; lên lịch và huỷ theo ID để T22 thêm), bản thật bằng `UserNotifications`, truyền vào từ target app; hiện banner cả khi app đang mở. `BudgetMonitor` theo dõi tháng hiện tại, chạy ở `MainTabView` để không phụ thuộc tab đang mở. Nhớ "đã báo" theo (danh mục, tháng, ngưỡng) trong `UserDefaults`. Xin quyền khi lưu ngân sách đầu tiên.
- **User chốt 28/12:** cha và con cùng vượt thì hai thông báo; nâng hạn mức hoặc bỏ rồi đặt lại trong cùng tháng thì không báo lại; bấm thông báo thì mở tab Ngân sách ở tháng này. Quy tắc chung (trong kế hoạch đã duyệt): ngân sách đang ở mức 80/100 mà máy này chưa báo trong tháng thì báo, kể cả khi hạn mức vừa đặt thấp hơn số đã chi hoặc máy khác ghi khoản chi.
- **Thử:** vượt 80% có một thông báo, vượt 100% có một thông báo; mở lại app không báo lại; từ chối quyền thì app vẫn chạy bình thường.
- **Test (notifier giả):** nhảy thẳng từ dưới 80% lên trên 100% chỉ báo mức 100%; chi giảm rồi tăng lại không báo lần hai; sang tháng mới thì theo dõi tháng mới.

### Giao dịch định kỳ

#### T19. Màn hình quy tắc định kỳ
- **Tách hai PR** (user chọn 29/12, vì ước khoảng 2.300 dòng): **T19a** là dữ liệu, rules đầy đủ, danh sách và form thêm; **T19b** là sửa, khoá sau kỳ đầu, dừng. Rules chỉ publish một lần, ở T19a. Cả hai chạy trên cùng ba máy ở mục 3b.
- **Làm:**
  - `DayKey`, `RecurringRule`, `RecurrenceSchedule` (tính các kỳ), `RecurringRuleRepository` với bản giả và bản Firestore; rules `recurringRules` kiểm dạng dữ liệu, kèm test.
  - Cài đặt → Recurring: danh sách (số tiền, tần suất, **kỳ tới**), form thêm/sửa, nút dừng có hỏi lại. **Chưa sinh giao dịch.**
- **Thử:** tạo quy tắc 31 hàng tháng, kỳ tới hiện đúng cuối tháng ngắn; sửa; dừng; tắt mạng vẫn tạo được.
- **Test:** vector JSON: 31/1 → 28/2 (29/2 năm nhuận) → 31/3; 29/2 hàng năm; hàng tuần qua năm mới; `startDay` ở tương lai; `endDay`.
- **Review kỹ:** `RecurrenceSchedule`; `updateFirestoreData` không chứa `lastOccurrence` và `isArchived`. **Publish rules trước khi thử app.**

#### T20. Tự ghi giao dịch tới hạn
- **User chốt 30/12 (khi lập plan T20):** câu hỏi trước khi dừng giữ nguyên, dù các ngày chưa ghi sẽ bị bỏ; ngày kết thúc bị đẩy khi dời ngày bắt đầu không cần trở về ngày cũ; server từ chối cả lần sửa khi hai máy chọn ngày không khớp là giới hạn đã biết (xem `DECISIONS.md`). Làm luôn lỗi 1 của review T19b: `kind` và `categoryId` ghi cùng nhau.
- Xoá câu "These transactions are not recorded automatically yet…" ở đầu danh sách Recurring (`RecurringListView.notice`), vì từ task này nó không còn đúng.
- Form sửa mở bằng bản sao lúc bấm, còn Save so với bản đang lưu. Nếu app ghi một kỳ trong lúc form đang mở, đổi tần suất hoặc ngày bắt đầu sẽ bị từ chối và form đóng (`.outdated`), các phần khác vẫn lưu được.
- Quy tắc tạo bằng bản T19 mà đã qua ngày bắt đầu sẽ bị ghi bù: xoá dữ liệu thử trước khi chạy T20.
- **Làm:** `RecurringRuleRepository.record` là một batch (giao dịch có ID cố định, `increment` số dư, con trỏ `lastOccurrence`). `RecurringRunner` chạy khi có quy tắc mới hoặc đổi, khi mở app, khi app về foreground và lúc qua nửa đêm, sinh theo thứ tự ngày. Giao dịch đã sinh có biểu tượng lặp trong tab Giao dịch. Bản giả từ chối kỳ đã sinh, giống rules.
- **Thử:** tạo quy tắc hằng ngày bắt đầu hôm nay, giao dịch hiện ngay, số dư ví đúng; tạo quy tắc hằng ngày bắt đầu **ngày mai** (chưa sinh kỳ nào), lùi `startDay` 3 ngày trên console, mở lại app thì có đủ các kỳ tới hôm nay (không cần đổi giờ máy); xoá một giao dịch đã sinh, mở lại app không sinh lại.
- **Test:** chạy hai lần chỉ sinh một lần; hai lời gọi chồng nhau; tiếp tục từ `lastOccurrence`; quy tắc đã dừng bị bỏ qua; sửa giao dịch đã sinh giữ nguyên `recurringRuleId`.
- **Review kỹ:** từng dòng của batch và của `RecurringRunner` (đọc trạng thái qua `await`).

#### T21. Chống sinh trùng giữa hai máy
- Từ T19, rules cho thành viên ghi `lastOccurrence` bất kỳ, miễn đúng dạng ngày. Task này siết: chỉ tăng, không xoá, và phải có giao dịch đi kèm.
- **Làm:** thắt rules cho giao dịch định kỳ và con trỏ như mục 2, kèm test emulator với hai client. Giao diện không đổi. Trước T21, rule `createdAt` không đổi đã chặn việc ghi đè một kỳ đã có; T21 chặn nốt việc sinh lại kỳ đã bị xoá và con trỏ đi lùi.
- **Thử:** hai simulator cùng hộ (cách làm ở phần "Two-device cases" của `MANUAL-TESTS.md`), một máy offline, cả hai cùng sinh một kỳ, bật mạng lại: một giao dịch, số dư cộng một lần.
- **Test:** hai client cùng sinh một kỳ; client offline sinh 3 kỳ khi client kia đã sinh kỳ đầu thì nhận 2; sinh lại kỳ đã xoá bị chặn; **giao dịch thường vẫn thêm, sửa, xoá được.**
- **Thêm sau T20 (user chọn 31/12):** chặn một lần ghi bị SDK gửi lại (app bị đóng trước khi nhận xác nhận), vì nó cộng trừ ví lần thứ hai, kể cả với giao dịch thường. Cách đã thử trên emulator: từ chối lần sửa giao dịch không đổi gì (`request.resource.data != resource.data`). Phải đi cùng rule không cho bỏ hoặc lùi `lastOccurrence`, vì lần tạo quy tắc bị gửi lại sẽ xoá con trỏ này. Có test emulator gửi lại batch tạo, sửa và batch ghi một kỳ, và chạy lại RCR-69 với bản có mạng trong chốc lát rồi mới tắt. Xem "A write can be sent twice" trong `DECISIONS.md`.
- **Review kỹ:** toàn bộ rules. Không merge T20 vào `main` khi chưa có T21.

#### T22. Nhắc giao dịch định kỳ
- **Làm:** `ReminderPlanner` thuần trong `LedgerCore` (các kỳ sắp tới lúc 9:00, tối đa 60, gần nhất trước); `ReminderSync` thay toàn bộ thông báo nhắc khi quy tắc đổi hoặc app về foreground, dùng `LocalNotifier` của T18 và thêm phần lên lịch, huỷ theo ID. Xin quyền khi lưu quy tắc đầu tiên nếu chưa xin.
- **Từ review T18, làm cùng task này:**
  - `followOpenedNotifications()` chạy trong `.task` của view: nếu task đó bị huỷ rồi chạy lại thì `AsyncStream` đã kết thúc, các lần bấm thông báo sau bị mất tới khi mở lại app. Để model giữ tác vụ nghe.
  - Hai test còn thiếu cho `BudgetMonitor`: đọc tháng **trước** `await`, và dừng vòng gửi khi bị huỷ.
- **Thử:** danh sách thông báo đang chờ (in ra log ở bản Debug) đúng ngày giờ; dừng quy tắc thì hết nhắc.
- **Test:** vector JSON: giới hạn 60, trộn quy tắc hằng ngày và hằng năm, đã qua 9:00 hôm nay.

### Kết

#### T23. Kiểm tra cuối sprint
- **Làm:** thêm bước ngân sách và định kỳ vào `docs/OFFLINE-CHECKLIST.md`, chạy cả checklist (kể cả bước tồn của tuần 1), chạy lại toàn bộ `MANUAL-TESTS.md` (cả case tuần 1 lẫn tuần 2) trên cả 7 máy ở mục 3b, sửa lỗi phát sinh. Gồm các case ICO của T11 trên ba máy chưa chạy và ICO-15 (gập máy).
- **Lỗi giao diện nhỏ dồn về đây** (user chọn 25/12: lỗi nhỏ có từ trước, tìm thấy khi làm task khác, thì ghi vào danh sách này, không mở task riêng):
  - iOS 26, tab Giao dịch: nút đổi tháng có lúc chuyển sang màu nhạt, khó thấy mũi tên trắng. Gặp trên iPhone 17 Pro Max sau khi cuộn xuống cuối danh sách, và trên iPhone SE ở cỡ chữ lớn nhất. Tab Báo cáo và Ngân sách tránh được nhờ `.padding(.top, 8)`. Ở T19b thấy thêm nút Back và nút + của màn Recurring, và nút Back của màn chọn danh mục.
  - Cần kiểm tra, chưa thấy lỗi: tab Ví, tên ví có bị mất chỗ khi số dư dài 15 chữ số ở cỡ chữ thường lớn nhất trên iOS 18 không (tab Ngân sách đã gặp và đã sửa).
  - Cần để ý, chỉ gặp một lần ở T16b và không lặp lại được: iOS 26.3, iPhone 17 Pro Max, lúc máy Mac quá tải, sau khi Save form ngân sách thì form đã đóng nhưng nút đổi tháng không có tác dụng.
  - Tab Giao dịch, số tiền 15 chữ số trở lên bị cắt bằng "…": ở dòng giao dịch khi dùng cỡ chữ thường lớn nhất, và ở số lớn trên đầu tab khi dùng cỡ trợ năng lớn nhất. Thấy ở T17 trên iPhone 17 (27), phần này T17 không sửa.
  - Cần kiểm tra: tab Giao dịch và Ví, số tiền ngắn có bị thu nhỏ dù còn chỗ không. Hai danh sách này xếp dòng bằng `AnyLayout` cùng `minimumScaleFactor`; ở T19a cách đó làm số tiền nhỏ hơn chữ bên cạnh, nên danh sách Recurring xếp như dòng ngân sách.
  - Tiêu đề "Hidden" trong Ví và Danh mục, và có thể cả tiêu đề ngày trong Giao dịch, là header được ghim mà không có nền. Ở cỡ chữ lớn nhất, các dòng cuộn qua có thể đè lên chữ; thấy ở mục "Ended" của Recurring trên iOS 26.3 và đã đổi mục đó thành một dòng thường.
- **Xong khi:** checklist đạt, mọi case có kết quả trên cả 7 máy, CI xanh.

## 4. Quy ước kỹ thuật (bổ sung cho tuần 1)

- Logic thuần (báo cáo, ngân sách, lịch định kỳ, kế hoạch nhắc) nằm trong `LedgerCore`, có unit test, không phụ thuộc SwiftUI/Firebase. Ngày "hôm nay" và `Calendar` luôn truyền vào (mặc định `.now`, `.ledger`), không gọi `Date()` bên trong.
- Phần trăm và tỉ lệ tính bằng số nguyên trên `Int64`; chỉ đổi sang `Double` trong view để vẽ thanh tiến độ/biểu đồ.
- Ghi offline như tuần 1: một `WriteBatch`, `commitInBackground`, không `await` server, không transaction; số dư chỉ đổi bằng `FieldValue.increment` trong cùng batch với giao dịch.
- `editableFirestoreData` không bao giờ chứa field chỉ ghi lúc tạo (`createdAt`, `createdBy`) hay field do hệ thống quản lý (`lastOccurrence`, `transactionsTotal`).
- Mọi tên field mới vào `FirestorePath`; mọi chuỗi giao diện và nội dung thông báo qua `Localizable.xcstrings`.
- `UserNotifications` chỉ dùng trong `LedgerFeatures` sau protocol `LocalNotifier`; test dùng bản giả, không gọi `UNUserNotificationCenter`.
- Swift Charts dùng thẳng trong `LedgerFeatures` (framework hệ thống, không phải phụ thuộc mới).
- Rules mới phải có test trong `firebase/tests/` (T13) và chạy trên Firestore emulator bằng `scripts/test-rules.sh` (firebase-tools 16 cần Java 25, script tự chọn) trước khi user publish.
- Form và danh sách mới giữ các guard đã có từ tuần 1: lưu hai lần chỉ ghi một lần; cờ lỗi tải được xoá khi tải lại; form chỉ mở khi đã có dữ liệu.
- Dùng component có sẵn (`Theme`, `CategoryPicker`, `CategoryLabel`, `MoneyInput`, `tabBarSpace()`…). Trên giao diện dùng chữ "Hide/Show" (ẩn/hiện), không dùng "Archive".

## 4b. Chuẩn bị cho bản Android (Jetpack Compose) sau này

**Yêu cầu bắt buộc (user nhắc lại 23/12):** mọi dữ liệu lưu trên Firestore phải dùng được cho **cả iOS lẫn Android**. Thiết kế field nào cũng phải trả lời được: Kotlin đọc và ghi field này thế nào, có ra đúng giá trị như Swift không?

Bản Android sẽ dùng chung Firebase project và dữ liệu. Thứ cần giữ chung là **hợp đồng dữ liệu**, không phải code Swift; Android hiểu khác iOS một chút là hai app ghi hỏng dữ liệu của nhau. Không dùng Kotlin Multiplatform: phần iOS đã viết bằng Swift.

- **`docs/DATA-CONTRACT.md`** (tiếng Anh, nguồn sự thật cho cả hai app): đường dẫn, tên field, kiểu (tiền là số nguyên 64-bit, `Long` bên Kotlin; `monthKey` `"2026-12"`; `DayKey` `"2026-12-21"`; enum lưu bằng chuỗi), quy ước ID (`{categoryId}_{monthKey}`, `{ruleId}_{yyyy-MM-dd}`: sai một ký tự là cơ chế chống trùng hỏng), cách ghi (một batch, `increment`, không ghi lại `createdAt`/`createdBy`, ví mới `transactionsTotal = 0`, giao dịch định kỳ `date` 12:00 trưa), field nào chỉ ghi lúc tạo, field nào hệ thống quản lý. **Task nào đổi dữ liệu Firestore thì cập nhật file này trong cùng commit.**
- **Test vector JSON** cho logic thuần của `LedgerCore` (đầu vào → kết quả mong đợi): số dư, báo cáo, ngân sách, lịch định kỳ và ID, kế hoạch nhắc. Test Swift đọc chúng ngay bây giờ; test Kotlin sau này đọc đúng các file đó. Bộ vector chính là đặc tả, khỏi mô tả thuật toán bằng lời. Ca nào quan trọng với dữ liệu dùng chung thì viết vào vector, không chỉ viết trong test Swift.
- **Test Security Rules trong repo** (`firebase/tests/`): rules bảo vệ dữ liệu cho cả hai app, nên test phải chạy lại được khi Android bắt đầu ghi.
- **Không lưu giá trị chỉ iOS hiểu vào Firestore:** `icon` dùng mã trung lập (T11), mỗi nền tảng tự ánh xạ. Áp dụng cho mọi field mới.
- **`docs/DECISIONS.md`** (tiếng Anh): quyết định và bẫy đã gặp, ví dụ luôn dùng lịch Gregorian (lịch Phật giáo lưu năm 2569), `Timestamp` lệch 1µs khi đổi qua lại, lần mở đầu listener bị `permission-denied` rồi gắn lại, xoá một giao dịch hai lần làm lệch số dư, chống sinh trùng giao dịch định kỳ.
- Chuỗi giao diện giữ key ổn định trong `Localizable.xcstrings` để chuyển sang `strings.xml`. Khi tách Firebase dev/prod ở tuần 3, tính sẵn chỗ cho app Android (package name, `google-services.json`).

### Những chỗ hai bản dễ lệch nhau

T12 đưa hết bảng này vào `docs/DATA-CONTRACT.md`. Phần về Kotlin là theo hiểu biết chung, kiểm lại khi viết bản Android.

| Chỗ | Lệch thế nào | Quy định chung |
|---|---|---|
| Tiền | Kotlin ghi `Double` thì rules từ chối | `Long` ↔ `Int64`; tối đa 15 chữ số, hai app cùng giới hạn |
| Field trống | Swift bỏ hẳn field, Kotlin hay ghi `null`; rules coi `null` là sai kiểu và từ chối cả batch | Không có giá trị thì **không ghi field**, không ghi `null` (`parentId`, `endDay`, `lastOccurrence`, `recurringRuleId`…) |
| Field `isArchived`, `isDefault`, `isRemoved` | Firestore trên Kotlin tự đặt tên theo getter, có thể thành `archived` | Tên field lấy từ hợp đồng, khai báo rõ bên Kotlin, không để tự suy ra |
| Sửa document | App này ghi đè cả document sẽ xoá field mà app kia mới thêm | Chỉ ghi field mình sửa (`updateData`); chỗ phải tạo-hoặc-sửa thì dùng `setData` với `merge: true` |
| `monthKey`, `DayKey` | Định dạng theo ngôn ngữ máy có thể ra chữ số khác 0–9 hoặc năm Phật lịch | Lịch Gregorian, chữ số ASCII, định dạng cố định, múi giờ của máy lúc ghi; `monthKey` chỉ ghi lại khi đổi ngày |
| Thời điểm | `Date` của Swift làm tròn khác `Timestamp` của Kotlin | Không ghi lại `createdAt`; không so sánh bằng nhau giữa hai máy |
| ID | Swift tạo UUID chữ hoa, Kotlin chữ thường | ID là chuỗi nguyên văn, phân biệt hoa thường, không đổi hoa/thường, kể cả khi ghép ID |
| Enum | App cũ gặp giá trị lạ sẽ bỏ qua cả document, làm tổng tiền sai | Chỉ thêm giá trị mới khi cả hai app đã đọc được |
| Icon, màu | Tên SF Symbol vô nghĩa trên Android | Mã trung lập (T11), màu `#RRGGBB` |
| Ví và danh mục mặc định | Mỗi app tự tạo một bộ khác nhau cho hộ mới | Một bộ duy nhất ghi trong file JSON cạnh test vector; test Swift so `HouseholdDefaults` với file đó |
| Phép tính | Làm tròn phần trăm, 31/1 → 28/2, hạn mức theo tháng | Test vector JSON, hai app cùng chạy |

**Đổi cấu trúc dữ liệu sau này:** chỉ thêm field, không đổi tên, không đổi kiểu, không đổi nghĩa của field cũ. App phải chạy được khi thiếu field mới. Quy định này áp dụng từ khi app có người dùng thật; trong lúc phát triển thì được đổi và xoá dữ liệu thử.

**Mỗi task có đụng Firestore (T11, T13, T16, T19, T20, T21)** phải có trong báo cáo: phần đã cập nhật ở `DATA-CONTRACT.md` (T11 thì T12 ghi), test vector mới, và một dòng trả lời "Android đọc/ghi phần này thế nào".

**Cần tài khoản dùng chung:** đăng nhập ẩn danh tạo tài khoản riêng cho từng máy, nên máy iOS và máy Android chỉ thấy cùng dữ liệu khi đã liên kết email. Phần này làm **đầu sprint 3** (user chốt 23/12, xem mục 4 của SPEC).

## 5. Bạn cần làm trước

1. ~~**Chốt các điểm về ngân sách và quy tắc định kỳ**~~: đã chốt 25/12 và 29/12, xem mục 1.
2. ~~**Node mới + Firebase CLI**~~: đã cài 23/12 (Node 26, `firebase-tools` 16.0.1, Java 25).
3. **Xoá dữ liệu thử trên project dev** khi review T11 (Claude chỉ cách).
4. **Publish rules** sau T13, T16, T19 và T21 (Claude báo khi tới lúc), bằng Firebase CLI hoặc dán trên console.
5. Khi app xin quyền thông báo trên simulator: bấm Allow.

## 6. Việc tồn từ tuần 1

- [ ] Đọc hiểu code T6–T10 (đã merge vào `main` qua PR #1): học song song, không chặn tuần 2. Lỗi tìm thấy thì sửa bằng commit mới.
- [ ] `docs/OFFLINE-CHECKLIST.md`: bước 6 (danh mục khi offline), 11 (đối chiếu `transactionsTotal` trên console), 12–13 (offline thật: tắt Wi-Fi Mac, mở lại app; cài mới khi offline). Chạy ở T23 hoặc sớm hơn.
- [x] T0: Firebase CLI / Node mới (đã cài 23/12).
- [ ] Rủi ro đã biết: hai máy cùng offline sửa/xoá một giao dịch có thể lệch số dư. T13 chặn trường hợp xoá hai lần bằng rules (`resource != null`); hai lần sửa thì vẫn có thể lệch.
- [ ] Đổi múi giờ: tiêu đề ngày theo múi giờ của máy nên có thể lệch tháng với danh sách. Chưa sửa.

**Trước khi làm chia sẻ gia đình** (từ review T18): hạn mức và giao dịch tới theo hai luồng riêng. Máy khác nâng hạn mức rồi chi quá mức cũ, mà ở máy này khoản chi tới trước, thì app báo "over the limit" sai và nhớ là đã báo, nên lần vượt thật không báo nữa. Hướng gợi ý, chưa thử: chờ khoảng 1 giây sau thay đổi cuối rồi mới xét; cách này chỉ giảm khả năng xảy ra.

**Ý tưởng để ngoài tuần 2** (muốn làm thì thêm task riêng):
- **Màn chi tiết ví** (bấm vào một ví): số dư ban đầu và thay đổi theo từng tháng. Cần truy vấn giao dịch theo ví và một index mới. Đề xuất: làm ở tuần 3 nếu còn thời gian.
- Thanh ở đầu tab Giao dịch so với ngân sách thay vì so với thu nhập. Đề xuất: giữ như hiện tại.

## 7. Rủi ro

- **CI mỗi PR mất khoảng 25 phút**, giới hạn là 30 phút. Test tăng dần nên có thể vượt; khi đó phải nâng giới hạn hoặc rút ngắn thời gian chạy.
- **Lỗi chỉ có trên Duo, hoặc trên máy Pro Max chưa tới lượt, sẽ lộ muộn, có khi tới T23.** Dành đủ thời gian cho T23. Nếu trễ thì cắt task theo thứ tự ở mục 3, không cắt test case hay lần chạy 7 máy cuối sprint.
- **Offline thật** (tắt Wi-Fi của Mac) và các bước cần Firebase console: Claude không tự làm được hết, sẽ ghi rõ case nào chờ user chạy.
- **Rules dùng `get`/`getAfter`/`existsAfter` cho giao dịch định kỳ:** mỗi lần ghi tốn thêm lượt đọc tính phí và rules phức tạp hơn. Chấp nhận vì đây là lớp duy nhất ngăn cộng số dư hai lần; phải thử trên emulator trước khi publish.
- **Số dư nhảy rồi về khi batch trùng bị từ chối:** máy offline lâu sẽ thấy giao dịch/số dư trùng trong lúc chờ server. Hết khi có mạng; ghi log.
- **Luồng đọc từ cache cũ ngay khi mở app** có thể làm bộ chạy sinh kỳ mà máy khác đã sinh. Rules chặn; nếu thấy phiền có thể chờ snapshot đầu tiên từ server (có hạn giờ) trước khi chạy.
- **Giới hạn 64 thông báo đang chờ của iOS:** chỉ lên lịch 60 kỳ gần nhất, làm mới mỗi lần app về foreground; người không mở app lâu sẽ hết nhắc.
- **Múi giờ:** `DayKey` theo lịch của máy; hai máy ở hai múi giờ khác nhau có thể sinh kỳ hôm nay lệch vài tiếng. Bản 1 một người dùng, chấp nhận.
- **Hợp đồng dữ liệu lệch với code:** `DATA-CONTRACT.md` chỉ đúng nếu được cập nhật cùng commit; review map của mỗi task có Firestore phải nhắc file này. Vector JSON giúp bắt lệch phần logic.
- **Thông báo ngân sách gửi trên từng máy:** hai máy có thể cùng báo một ngưỡng. Chấp nhận ở bản 1.
- **Đổi ngày giờ trên simulator để thử định kỳ** có thể làm Firebase Auth/Firestore báo lỗi chứng chỉ; thử bằng test với `now` giả là chính, trên simulator thì sửa `startDay` trên console (T20).
