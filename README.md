# Teleport Cam cho macOS

Ứng dụng webcam dùng cử chỉ hai ngón tay chạm trán để biến mất rồi xuất hiện với vệt sáng và âm thanh. AVFoundation đọc camera, Vision nhận diện khuôn mặt và bàn tay, Core Image dựng hiệu ứng. Khung hình và ảnh nền được xử lý trong bộ nhớ trên máy.

## Nguồn gốc và tác giả

Bản macOS được viết lại bằng Swift và Objective-C, lấy cảm hứng từ hiệu ứng dịch chuyển bằng cử chỉ hai ngón tay trong **Teleportation Cam** cho Windows của **VanDung279206**. [Dự án gốc của VanDung279206](https://github.com/VanDung279206/Teleportation-Cam)

## Sử dụng

1. [Build ứng dụng từ mã nguồn](#build-từ-mã-nguồn) rồi mở **build/Teleport Cam.app**, chọn camera, bấm **Bật camera** và cho phép truy cập khi macOS hỏi.
2. Đặt camera cố định và rời khỏi khung hình khoảng hai giây để ứng dụng tự chụp phòng trống. Muốn chụp lại, bấm **Chụp nền** rồi bước ra trong ba giây.
3. Trở vào khung hình, giữ đầu ngón trỏ và ngón giữa gần trán khoảng nửa giây. Khi đang ẩn, người xem thấy ảnh nền tĩnh. Hạ tay rồi lặp lại cử chỉ để xuất hiện.
4. Dùng nút **Tắt camera** khi hoàn tất. Nếu đổi vị trí camera hay ánh sáng trong phòng, chụp lại nền.

| Phím khi ứng dụng đang được chọn | Thao tác |
| --- | --- |
| F9 | Dịch chuyển với hiệu ứng |
| F10 | Ẩn ngay |
| F8 | Hiện ngay |
| ⌘B | Chụp nền sau ba giây |

Trên bàn phím dùng hàng F để điều khiển đa phương tiện, giữ thêm **Fn** hoặc **🌐**.

## Dùng trong cuộc gọi qua OBS Studio

1. Cài OBS Studio vào thư mục Applications rồi bật camera trong Teleport Cam. Ứng dụng sẽ phát luồng Syphon mang tên **Teleport Cam Video** khi camera hoạt động.
2. Trong OBS, thêm nguồn **Syphon**, chọn **Teleport Cam Video** của Teleport Cam rồi chọn **Transform → Fit to Screen**. Cửa sổ xem trước có thể bị che mà video vẫn được gửi trực tiếp vào OBS. Nếu dùng cách ghi cửa sổ, bấm **Mở đầu ra OBS** và chọn cửa sổ **Teleport Cam Output** trong nguồn **macOS Screen Capture**.
3. Bấm **Start Virtual Camera** trong OBS, rồi chọn **OBS Virtual Camera** làm camera trong ứng dụng gọi video. Âm thanh hiệu ứng phát qua loa của Mac.

[Hướng dẫn nguồn cửa sổ của OBS](https://obsproject.com/kb/macos-screen-capture-source) · [Hướng dẫn camera ảo](https://obsproject.com/kb/virtual-camera-guide)

## Build từ mã nguồn

Trên macOS 14 trở lên với Xcode Command Line Tools và macOS SDK 14 trở lên, chạy từ thư mục dự án.

```sh
./scripts/build.sh
open "build/Teleport Cam.app"
```

Script build cho kiến trúc của máy đang chạy và ký ad hoc để dùng cục bộ.

## Kiểm thử

```sh
./scripts/test.sh
```

Bộ kiểm thử dùng khung hình tổng hợp để kiểm tra hai chiều hiệu ứng, thao tác ẩn/hiện ngay, thời gian giữ và nhả cử chỉ, cùng điều kiện tự chụp nền.
