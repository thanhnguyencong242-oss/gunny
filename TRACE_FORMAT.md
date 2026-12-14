# U01 · Kiểm tra thời gian khởi động ngoại tuyến

Dùng PowerShell 7 từ thư mục này. Mẫu `demo.jsonl` và toàn bộ lượt thử đều giả lập.

~~~powershell
./Test-Trace.ps1
$report = ./Measure-Trace.ps1 ./demo.jsonl
$report.groups | Format-Table
$report.runs | ConvertTo-Json -Depth 6
~~~

Mẫu có một lượt warm 5.000 ms nên trạng thái là `incomplete`. Hai tác vụ con chồng lấn, tổng thời gian cha là 3.000 ms, phần riêng của cha là 600 ms.

## Cách tích hợp khi có lab

Nạp `. ./Qpc.ps1`, tạo `$clock = New-Gun11Clock -Run w01 -Group warm` trước khi đo. `Add-Gun11Mark $clock T0` lấy QPC trực tiếp. Để hạn chế độ trễ gọi PowerShell, nên chụp `$tick = [Diagnostics.Stopwatch]::GetTimestamp()` sát sự kiện và truyền `-Ticks $tick`. Mỗi bộ đệm có một luồng ghi. Chỉ sau mốc cuối mới ghi `ConvertTo-Gun11JsonLines $clock | Set-Content -Encoding utf8 -LiteralPath ./w01.jsonl`. Chọn tên tệp mới cho mỗi lượt. Ghép các dòng từ cùng biến thể, cấu hình máy và phiên bản đo trước khi phân tích.

| Mốc | Điều kiện do harness xác minh |
|---|---|
| T0 | Ngay trước tạo tiến trình PowerShell khởi động |
| T1, T2, T3, T4 | Đúng PID và đường dẫn tiến trình lắng nghe Center 8966, WCF 2019, Fight 1910, Road 4396. T1 và T2 có thể đảo thứ tự. |
| T5 | Đủ bốn cổng, ServerList có tham số rnd, HTTP 200, XML thành công, IP lab, cổng 4396 và trạng thái hợp lệ |
| Template, T6 | Lần lượt kiểm Template và Box sau giải nén, khớp cấu trúc, số dòng và hash manifest |
| Tready | Tùy chọn, khi GameServer.Start trả true |
| end | Kết thúc thu thập sau T6 và các điểm đo bổ sung. Ghi `Add-Gun11Mark $clock end timeout` hoặc `fail` nếu lỗi. |

Mỗi dòng JSON có `run` duy nhất cho lượt, `group` thuộc warm/cold/ensure/bot, `hz` bằng Stopwatch.Frequency, `ticks` QPC nguyên 64 bit, `pid`, `tid`, `name` và `status` thuộc ok/fail/timeout. Chỉ ghép sự kiện cùng máy và cùng lần khởi động hệ điều hành trong mỗi lượt. Không ghi chuỗi kết nối, tham số SQL hay thông tin đăng nhập.

Các điểm đo bổ sung dùng `name` là enter/leave/fail, đặt sát lời gọi producer. Cặp sự kiện cùng `id`, `parent` (gốc dùng dấu -), `module`, `mvid`, `method`, `offset` hex. Ghi thêm `cpuTicks`, `allocBytes`, `rows`, `connections`, dùng null nếu chưa đo. Mẫu nằm cuối demo.jsonl. Chỉ trừ hợp các khoảng của con trực tiếp nằm trong cha. Kết quả là thời gian thực đã trừ khoảng con, chưa xác định đường găng của các nhánh song song.

## Đọc kết quả

Thống kê min, median, p95 hạng gần nhất và max trên lượt thành công. Báo số lỗi, timeout, thiếu mốc và lượt vượt 5 giây riêng. Warm và cold cần mỗi nhóm ít nhất 20 lượt, mọi lượt thành công và không lượt nào vượt 5 giây. Mục tiêu tối ưu là 4 giây. Ensure dự kiến 10 lượt và bot được tách riêng. Dữ liệu sai cấu trúc, lặp mốc hoặc đảo thứ tự bắt buộc làm dừng phân tích.

`gate5s` chỉ đánh giá dữ liệu thời gian đã cung cấp. Cần đối chiếu danh sách lượt dự kiến để phát hiện lượt mất toàn bộ log. Công cụ chưa liên kết launcher, probe IL, ETW hay dịch vụ, không tự xác minh PID/HTTP hoặc nội dung cache. Chưa có số đo thật của Road.
