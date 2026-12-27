# Offline checklist / Checklist offline

Manual checks that writes work without a connection and sync correctly afterwards.
Run them after any change to repositories, view model writes or Firestore rules.

*Kiểm tay rằng thao tác ghi chạy được khi không có mạng và đồng bộ đúng khi có mạng lại.
Chạy lại mỗi khi sửa repository, phần ghi dữ liệu trong view model hoặc Firestore rules.*

## How to go offline / Cách chuyển sang offline

- **Simulator (Debug build):** Settings → Debug → turn off **Firestore network**. Firestore then
  reads from its cache and keeps writes on the device, as with no connection. The switch resets
  to on when the app restarts. It does not affect Firebase Auth.

  *Simulator (bản Debug): Settings → Debug → tắt **Firestore network**. Lúc đó Firestore đọc từ
  cache và giữ các lần ghi trên máy, như khi mất mạng. Mở lại app thì công tắc tự bật lại.
  Công tắc không ảnh hưởng Firebase Auth.*
- **Real offline** (Mac Wi-Fi off, or a device in airplane mode): needed for the items marked
  *real offline*, because restarting the app turns the Debug switch back on.

  *Offline thật (tắt Wi-Fi của Mac, hoặc bật chế độ máy bay trên máy thật): bắt buộc cho các bước
  ghi "Real offline", vì mở lại app thì công tắc Debug tự bật lại.*

Start from an app that has already launched once online (the first launch needs the network to
create the anonymous account and household).

*Bắt đầu từ một app đã từng mở khi có mạng (lần mở đầu tiên cần mạng để tạo tài khoản ẩn danh
và hộ gia đình).*

## Checks / Các bước kiểm

| # | Step / Bước | Expected / Kết quả mong đợi |
|---|---|---|
| 1 | Go offline. Add a wallet with an initial balance.<br>*Chuyển sang offline. Thêm một ví có số dư ban đầu.* | It appears at once with that balance; the total updates.<br>*Ví hiện ngay với số dư đó; tổng số dư cập nhật.* |
| 2 | Add an expense in that wallet.<br>*Thêm một khoản chi vào ví đó.* | The row appears at once under today; month totals and the wallet balance drop by the amount.<br>*Dòng mới hiện ngay dưới ngày hôm nay; tổng của tháng và số dư ví giảm đúng số tiền.* |
| 3 | Add an income.<br>*Thêm một khoản thu.* | Totals and balance rise by the amount.<br>*Tổng và số dư tăng đúng số tiền.* |
| 4 | Edit the expense: change the amount and move it to another wallet.<br>*Sửa khoản chi: đổi số tiền và chuyển sang ví khác.* | Both wallets' balances change by the right amounts.<br>*Số dư của cả hai ví thay đổi đúng.* |
| 5 | Delete the income, tapping Delete in the question twice quickly.<br>*Xoá khoản thu, bấm Delete ở câu hỏi hai lần thật nhanh.* | The row disappears; the balance drops by the amount once.<br>*Dòng biến mất; số dư chỉ giảm một lần.* |
| 6 | Add a category and use it in a new transaction.<br>*Thêm một danh mục và dùng nó cho một giao dịch mới.* | The category is in the form at once; the transaction shows its icon.<br>*Danh mục có ngay trong form; giao dịch hiện icon của danh mục.* |
| 7 | Archive and restore a wallet.<br>*Lưu trữ rồi khôi phục một ví.* | It moves between sections; the total follows.<br>*Ví chuyển giữa hai mục; tổng số dư thay đổi theo.* |
| 8 | No alert appeared during steps 1–7.<br>*Không có alert nào trong các bước 1–7.* | — |
| 9 | Go back online.<br>*Bật mạng lại.* | Nothing changes on screen; balances stay the same.<br>*Màn hình không đổi; số dư giữ nguyên.* |
| 10 | Check the app log (`subsystem == "FamilyLedger"`).<br>*Xem log của app (`subsystem == "FamilyLedger"`).* | No "failed on the server" or "Skipped a document" messages: the server accepted every queued write.<br>*Không có dòng "failed on the server" hay "Skipped a document": server đã nhận mọi lần ghi trong hàng đợi.* |
| 11 | Check the Firestore console.<br>*Kiểm tra trên Firestore console.* | Wallet `transactionsTotal` values match the screen; deleted transactions are gone.<br>*`transactionsTotal` của từng ví khớp với màn hình; giao dịch đã xoá không còn.* |
| 12 | *Real offline:* quit and relaunch the app while offline.<br>*Offline thật: thoát rồi mở lại app khi không có mạng.* | The data from before is still shown (from the cache).<br>*Dữ liệu cũ vẫn hiện (lấy từ cache).* |
| 13 | *Real offline:* first launch of a fresh install while offline.<br>*Offline thật: cài mới rồi mở lần đầu khi không có mạng.* | "Couldn't Connect" with Try Again; it works once back online.<br>*Hiện "Couldn't Connect" kèm nút Try Again; có mạng lại thì chạy được.* |

## Results / Kết quả

| Date / Ngày | Build | Steps / Bước | Result / Kết quả | Notes / Ghi chú |
|---|---|---|---|---|
| 2026-12-17 | Debug, iPhone 17 simulator (iOS 26.3), dev project | 1–5, 7–10 | Pass / Đạt | Debug switch only. 6, 11–13 not run yet.<br>*Chỉ dùng công tắc Debug. Bước 6, 11–13 chưa chạy.* |
