import os
import subprocess
import sys

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    print("=== CHỤP ẢNH MÀN HÌNH GIẢ LẬP CHO APKPURE ===")
    print("Đảm bảo LDPlayer 14 đang mở và hiển thị đúng màn hình bạn muốn chụp.")
    print("Nhấn Enter để chụp từng ảnh (tổng cộng 5 ảnh: screenshot_1.png -> screenshot_5.png).\n")

    for i in range(1, 6):
        input(f"[{i}/5] Di chuyển đến màn hình thứ {i} trên LDPlayer rồi nhấn Enter để chụp...")
        out_path = os.path.join(OUT_DIR, f"screenshot_{i}.png")
        try:
            res = subprocess.run(
                ["adb", "exec-out", "screencap", "-p"],
                capture_output=True,
                check=True,
            )
            # Đảm bảo dữ liệu PNG không bị lỗi CRLF trên Windows
            data = res.stdout.replace(b"\r\n", b"\n") if not res.stdout.startswith(b"\x89PNG\r\n") else res.stdout
            with open(out_path, "wb") as f:
                f.write(res.stdout)
            print(f"  -> Đã lưu: {out_path} ({len(res.stdout) / 1024:.1f} KB)\n")
        except FileNotFoundError:
            print("Lỗi: Không tìm thấy lệnh 'adb'. Hãy kiểm tra biến môi trường PATH.")
            sys.exit(1)
        except subprocess.CalledProcessError as e:
            print(f"Lỗi khi chạy adb screencap: {e.stderr.decode(errors='ignore')}")
            sys.exit(1)

    print("Hoàn tất! Toàn bộ 5 ảnh màn hình đã được lưu trong thư mục apkpure_assets/.")


if __name__ == "__main__":
    main()
