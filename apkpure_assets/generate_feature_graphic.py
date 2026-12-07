import math
import os
from PIL import Image, ImageDraw, ImageFont

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
ICON_PATH = os.path.join(BASE_DIR, "icon_512x512.png")
OUT_PATH = os.path.join(BASE_DIR, "feature_graphic.png")

WIDTH = 1024
HEIGHT = 500


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    win_fonts = r"C:\Windows\Fonts"
    candidates = (
        ["segoeuib.ttf", "arialbd.ttf"] if bold else ["segoeui.ttf", "arial.ttf"]
    )
    for name in candidates:
        path = os.path.join(win_fonts, name)
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def create_healthcare_background(w: int, h: int) -> Image.Image:
    """Tạo nền gradient xanh y tế hiện đại kích thước w x h."""
    bg = Image.new("RGB", (w, h))
    draw = ImageDraw.Draw(bg)

    # Gradient chéo từ xanh navy đậm (#0B1728) sang xanh y tế (#0E4A5C)
    c1 = (11, 23, 40)
    c2 = (14, 74, 92)
    for y in range(h):
        ty = y / max(h - 1, 1)
        r = int(c1[0] * (1 - ty) + c2[0] * ty)
        g = int(c1[1] * (1 - ty) + c2[1] * ty)
        b = int(c1[2] * (1 - ty) + c2[2] * ty)
        draw.line([(0, y), (w, y)], fill=(r, g, b))

    # Vẽ lớp phủ đồ họa (ánh sáng glow, lưới chấm & sóng nhịp tim ECG) bằng RGBA rồi gộp về RGB
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    odraw = ImageDraw.Draw(overlay)

    # Vòng tròn glow trang trí bên phải & bên trái
    odraw.ellipse([-120, -140, 380, 360], fill=(45, 212, 191, 28))
    odraw.ellipse([660, 140, 1180, 660], fill=(56, 189, 248, 32))
    odraw.ellipse([720, -120, 1080, 240], fill=(52, 211, 153, 20))

    # Lưới chấm công nghệ nhẹ
    for gx in range(24, w, 40):
        for gy in range(24, h, 40):
            odraw.point((gx, gy), fill=(148, 224, 240, 55))

    # Đường sóng điện tim ECG chạy ngang phía dưới làm điểm nhấn y tế
    ecg_pts = []
    base_y = 415
    for x in range(0, w, 2):
        cycle = x % 240
        dy = 0.0
        if 50 <= cycle < 66:
            dy = -12 * math.sin((cycle - 50) / 16 * math.pi)
        elif 82 <= cycle < 90:
            dy = 14 * ((cycle - 82) / 8)
        elif 90 <= cycle < 104:
            dy = -56 * math.sin((cycle - 90) / 14 * math.pi)
        elif 104 <= cycle < 112:
            dy = 18 * (1 - (cycle - 104) / 8)
        elif 136 <= cycle < 170:
            dy = -16 * math.sin((cycle - 136) / 34 * math.pi)
        ecg_pts.append((x, base_y + dy))

    if len(ecg_pts) > 1:
        odraw.line(ecg_pts, fill=(45, 212, 191, 95), width=3)

    combined = Image.alpha_composite(bg.convert("RGBA"), overlay)
    return combined.convert("RGB")


def main() -> None:
    canvas = create_healthcare_background(WIDTH, HEIGHT).convert("RGBA")
    draw = ImageDraw.Draw(canvas)

    # Chèn logo từ icon_512x512.png bên trái
    if not os.path.exists(ICON_PATH):
        raise FileNotFoundError(f"Không tìm thấy file icon: {ICON_PATH}")

    icon_size = 220
    icon = Image.open(ICON_PATH).convert("RGBA").resize((icon_size, icon_size), Image.Resampling.LANCZOS)

    # Bo góc icon & khung phát sáng nhẹ
    icon_x = 95
    icon_y = (HEIGHT - icon_size) // 2 - 10
    draw.rounded_rectangle(
        [icon_x - 10, icon_y - 10, icon_x + icon_size + 10, icon_y + icon_size + 10],
        radius=48,
        fill=(255, 255, 255, 20),
        outline=(86, 224, 240, 170),
        width=3,
    )

    mask = Image.new("L", (icon_size, icon_size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, icon_size, icon_size], radius=40, fill=255)
    canvas.paste(icon, (icon_x, icon_y), mask)

    # Phần chữ bên phải
    text_x = 365
    f_badge = load_font(18, bold=True)
    f_title = load_font(72, bold=True)
    f_sub = load_font(26, bold=False)
    f_tag = load_font(19, bold=True)

    # Nhãn trên cùng
    draw.rounded_rectangle([text_x, 112, text_x + 280, 148], radius=18, fill=(45, 212, 191, 40), outline=(45, 212, 191, 180), width=2)
    draw.text((text_x + 140, 130), "TRỢ LÝ SỨC KHỎE AI", font=f_badge, fill=(86, 224, 240, 255), anchor="mm")

    # Tên ứng dụng SmartHealth
    draw.text((text_x, 168), "SmartHealth", font=f_title, fill=(248, 250, 252, 255))

    # Mô tả ngắn
    draw.text(
        (text_x, 260),
        "Theo dõi Huyết áp, Nhịp tim, Giấc ngủ & Môi trường",
        font=f_sub,
        fill=(203, 213, 225, 255),
    )

    # Các thẻ tính năng nhỏ
    tags = ["Huyết áp & ECG", "Gemini AI", "Cảnh báo AQI"]
    tx = text_x
    for tag in tags:
        bbox = draw.textbbox((0, 0), tag, font=f_tag)
        tw = bbox[2] - bbox[0]
        pill_w = tw + 34
        draw.rounded_rectangle(
            [tx, 318, tx + pill_w, 358],
            radius=14,
            fill=(15, 35, 58, 210),
            outline=(86, 224, 240, 120),
            width=1,
        )
        draw.text((tx + pill_w // 2, 338), tag, font=f_tag, fill=(52, 211, 153, 255), anchor="mm")
        tx += pill_w + 14

    # Chuyển hẳn sang RGB (không còn kênh alpha) trước khi lưu PNG
    final_rgb = canvas.convert("RGB")
    final_rgb.save(OUT_PATH, format="PNG", optimize=True)
    print(f"Saved: {OUT_PATH} | Size: {final_rgb.size} | Mode: {final_rgb.mode}")


if __name__ == "__main__":
    main()
