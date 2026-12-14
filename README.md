# gunny

Công cụ kiểm chứng ngoại tuyến được phát triển trong quá trình phân tích và tối ưu Gunny 11.8.

Kho hiện gồm bộ phân tích thời gian khởi động và thuật toán gom dữ liệu phần thưởng. Đây là các công cụ hỗ trợ đang phát triển; chưa phải bản game hoàn chỉnh, bản phát hành server hay bằng chứng game đã khởi động dưới 5 giây.

## Thành phần

| Tệp | Chức năng |
| --- | --- |
| `BoxIndex.cs` | Gom các dòng theo khóa trong một lượt, bảo toàn tham chiếu, dòng trùng và thứ tự trong từng nhóm. |
| `Test-BoxIndex.ps1` | Đối chiếu với cách quét lặp bằng dữ liệu giả lập, gồm khóa phân biệt hoa thường, nhóm xen kẽ và tham chiếu trùng. |
| `Qpc.ps1` | Thu mốc thời gian bằng `Stopwatch` và xuất JSONL. |
| `Measure-Trace.ps1` | Kiểm tra trace, phân tích thời gian riêng/tổng của span, thống kê median và p95. |
| `Test-Trace.ps1` | Kiểm thử dữ liệu giả lập: mốc 5 giây, lỗi/timeout, span chồng lấn, dữ liệu sai và số mẫu tối thiểu. |
| `demo.jsonl` | Trace giả lập để chạy thử công cụ. |
| `TRACE_FORMAT.md` | Định dạng trace, ý nghĩa các mốc và giới hạn phép đo. |

## Chạy thử

Cần **PowerShell 7** có lệnh `Add-Type` hoạt động. Chạy từ thư mục kho:

```powershell
pwsh -NoProfile -File ./Test-BoxIndex.ps1
pwsh -NoProfile -File ./Test-Trace.ps1

$report = ./Measure-Trace.ps1 -Path ./demo.jsonl
$report.groups | Format-Table
$report.runs | ConvertTo-Json -Depth 6
```

Các kiểm thử đi kèm dùng dữ liệu tự tạo, không cần SQL, server hay tài khoản game. Mẫu demo chỉ có một lượt warm nên kết quả cổng 5 giây là `incomplete`.

## Kết quả và trạng thái

- Trong phiên phân tích ngoại tuyến ngày 14/12/2026, phần gom 18.766 dòng thành 2.296 nhóm được đo 11 lượt: trung vị cách quét lặp 146,3871 ms, cách gom một lượt 0,8108 ms.
- Đối chiếu ngoại tuyến đã kiểm tra cùng dòng, thứ tự và tham chiếu đối tượng. Các số đo này chỉ áp dụng cho bước gom dữ liệu trên máy đã thử, không đại diện thời gian khởi động toàn bộ game.
- Bộ phân tích trace vượt qua 14 kiểm tra giả lập. Kho có thêm kiểm thử thuật toán gom nhóm chạy độc lập với dữ liệu game.
- Chưa xác nhận mục tiêu khởi động dưới 5 giây trong môi trường game thực tế. Công cụ không tự xác minh cổng mạng, HTTP, SQL hay nội dung cache.

Dữ liệu game dùng trong lần đo nội bộ không được phân phối trong kho này; bạn có thể tái hiện kiểm thử chức năng bằng dữ liệu giả lập đi kèm, nhưng không tái hiện chính xác số đo nội bộ khi thiếu dữ liệu và môi trường tương ứng.

## Hướng phát triển

- Kết nối bộ đo với môi trường thử nghiệm cô lập.
- Thu các lượt warm/cold đầy đủ và giữ cả lỗi, timeout trong báo cáo.
- Kiểm chứng tích hợp và khả năng hoàn tác trước khi áp dụng tối ưu vào game.

## Phạm vi phân phối

Kho chỉ chứa mã công cụ hỗ trợ và tài liệu được viết trong phiên làm việc. Không kèm DLL/SWF, tài nguyên game, bản sao SQL, dữ liệu người chơi hoặc thông tin đăng nhập.

## Giấy phép

Mã công cụ hỗ trợ và tài liệu do chủ kho cung cấp trong kho này được phát hành theo [giấy phép MIT](LICENSE), bản quyền © 2026 Chu Gia Bảo. Bạn có thể sử dụng, sửa đổi và phân phối, kể cả cho mục đích thương mại, khi giữ lại thông báo bản quyền và giấy phép. Phần mềm được cung cấp nguyên trạng, không có bảo đảm.

Giấy phép này chỉ áp dụng cho phần mã và tài liệu mà chủ kho có quyền cấp phép. Không cấp quyền đối với game Gunny, DLL/SWF, hình ảnh, âm thanh, dữ liệu hay tài nguyên thuộc bên thứ ba. Nếu bổ sung thành phần bên thứ ba, phải giữ giấy phép và thông báo bản quyền tương ứng của thành phần đó.
