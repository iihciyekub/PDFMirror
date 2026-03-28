from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path("/Users/iipro/iiworkspace/untitled folder")

MAC_APPICON_FILES = [
    "icon-16.png",
    "icon-16@2x.png",
    "icon-32.png",
    "icon-32@2x.png",
    "icon-128.png",
    "icon-128@2x.png",
    "icon-256.png",
    "icon-256@2x.png",
    "icon-512.png",
    "icon-512@2x.png",
]

IOS_ASSET_FILES = [
    "icon-20.png",
    "icon-20@2x-ipad.png",
    "icon-20@2x.png",
    "icon-20@3x.png",
    "icon-29.png",
    "icon-29@2x-ipad.png",
    "icon-29@2x.png",
    "icon-29@3x.png",
    "icon-40.png",
    "icon-40@2x-ipad.png",
    "icon-40@2x.png",
    "icon-40@3x.png",
    "icon-60@2x.png",
    "icon-60@3x.png",
    "icon-76.png",
    "icon-76@2x.png",
    "icon-83.5@2x.png",
    "icon-1024.png",
]

IOS_EXPORT_FILES = [
    "AppIcon20x20.png",
    "AppIcon20x20@2x-iphone.png",
    "AppIcon20x20@2x.png",
    "AppIcon20x20@3x.png",
    "AppIcon29x29.png",
    "AppIcon29x29@2x-iphone.png",
    "AppIcon29x29@2x.png",
    "AppIcon29x29@3x.png",
    "AppIcon40x40.png",
    "AppIcon40x40@2x-iphone.png",
    "AppIcon40x40@2x.png",
    "AppIcon40x40@3x.png",
    "AppIcon60x60@2x.png",
    "AppIcon60x60@3x.png",
    "AppIcon76x76.png",
    "AppIcon76x76@2x.png",
    "AppIcon83.5x83.5@2x.png",
    "AppIcon1024.png",
]


def lerp(start: int, end: int, t: float) -> int:
    return round(start + (end - start) * t)


def blend(a: tuple[int, int, int, int], b: tuple[int, int, int, int], t: float) -> tuple[int, int, int, int]:
    return tuple(lerp(x, y, t) for x, y in zip(a, b))


def rounded_mask(size: int, radius: int, inset: int = 0) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(
        [inset, inset, size - inset - 1, size - inset - 1],
        radius=max(1, radius - inset),
        fill=255,
    )
    return mask


def vertical_gradient(size: int, top: tuple[int, int, int, int], bottom: tuple[int, int, int, int]) -> Image.Image:
    image = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(image)
    for y in range(size):
        t = y / max(1, size - 1)
        draw.line((0, y, size, y), fill=blend(top, bottom, t))
    return image


def horizontal_gradient(size: int, left: tuple[int, int, int, int], right: tuple[int, int, int, int]) -> Image.Image:
    image = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(image)
    for x in range(size):
        t = x / max(1, size - 1)
        draw.line((x, 0, x, size), fill=blend(left, right, t))
    return image


def soft_highlight(size: int, box: tuple[int, int, int, int], color: tuple[int, int, int, int], blur: int) -> Image.Image:
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw.ellipse(box, fill=color)
    return layer.filter(ImageFilter.GaussianBlur(radius=blur))


def paste_with_mask(base: Image.Image, overlay: Image.Image, mask: Image.Image) -> None:
    clipped = Image.new("RGBA", base.size, (0, 0, 0, 0))
    clipped.paste(overlay, (0, 0), mask)
    base.alpha_composite(clipped)


def draw_panel_shadow(base: Image.Image, rect: list[int], radius: int, alpha: int) -> None:
    shadow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    shadow_draw = ImageDraw.Draw(shadow)
    shadow_draw.rounded_rectangle(rect, radius=radius, fill=(0, 0, 0, alpha))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=max(4, base.width // 46)))
    base.alpha_composite(shadow)


def draw_document_panel(base: Image.Image, rect: list[int], fold_left: bool) -> None:
    radius = max(8, base.width // 18)
    panel_mask = Image.new("L", base.size, 0)
    mask_draw = ImageDraw.Draw(panel_mask)
    mask_draw.rounded_rectangle(rect, radius=radius, fill=255)

    panel = vertical_gradient(base.width, (245, 245, 247, 255), (206, 206, 210, 255))
    side_light = horizontal_gradient(base.width, (255, 255, 255, 60), (0, 0, 0, 0))
    if not fold_left:
        side_light = side_light.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    panel.alpha_composite(side_light)
    paste_with_mask(base, panel, panel_mask)

    draw = ImageDraw.Draw(base)
    draw.rounded_rectangle(rect, radius=radius, outline=(255, 255, 255, 60), width=max(1, base.width // 170))

    fold_width = max(8, base.width // 8)
    if fold_left:
        fold = [
            (rect[0], rect[1] + fold_width),
            (rect[0] + fold_width, rect[1]),
            (rect[0], rect[1]),
        ]
        fold_shadow = [
            (rect[0], rect[1] + fold_width + max(2, base.width // 90)),
            (rect[0] + fold_width + max(2, base.width // 90), rect[1]),
            (rect[0], rect[1]),
        ]
    else:
        fold = [
            (rect[2] - fold_width, rect[1]),
            (rect[2], rect[1] + fold_width),
            (rect[2], rect[1]),
        ]
        fold_shadow = [
            (rect[2] - fold_width - max(2, base.width // 90), rect[1]),
            (rect[2], rect[1] + fold_width + max(2, base.width // 90)),
            (rect[2], rect[1]),
        ]

    draw.polygon(fold_shadow, fill=(0, 0, 0, 28))
    draw.polygon(fold, fill=(255, 255, 255, 120))

    line_color = (98, 98, 104, 210)
    text_start = rect[1] + max(14, base.width // 10)
    line_height = max(3, base.width // 64)
    line_gap = max(10, base.width // 15)
    left = rect[0] + max(12, base.width // 18)
    right = rect[2] - max(14, base.width // 16)
    short_right = rect[0] + int((rect[2] - rect[0]) * 0.68)
    for index in range(3):
        y = text_start + index * line_gap
        draw.rounded_rectangle(
            [left, y, right if index < 2 else short_right, y + line_height],
            radius=max(1, line_height // 2),
            fill=line_color,
        )


def make_app_icon(size: int) -> Image.Image:
    icon = Image.new("RGBA", (size, size), (255, 255, 255, 255))

    draw = ImageDraw.Draw(icon)
    stroke_color = (18, 18, 20, 255)
    stroke_width = max(18, size // 9)
    stroke_radius = max(16, size // 10)

    outer_left = int(size * 0.18)
    outer_top = int(size * 0.19)
    outer_right = int(size * 0.78)
    outer_bottom = int(size * 0.77)

    # Reference mark: an open rounded square frame with a detached rounded block.
    draw.line(
        [(outer_left, outer_bottom), (outer_left, outer_top), (outer_right, outer_top)],
        fill=stroke_color,
        width=stroke_width,
        joint="curve",
    )
    draw.line(
        [(outer_left, outer_bottom), (int(size * 0.47), outer_bottom)],
        fill=stroke_color,
        width=stroke_width,
    )
    draw.line(
        [(outer_right, outer_top), (outer_right, int(size * 0.52))],
        fill=stroke_color,
        width=stroke_width,
    )

    frame_corners = [
        [outer_left - stroke_width // 2, outer_top - stroke_width // 2, outer_left + stroke_width // 2, outer_top + stroke_width // 2],
        [outer_right - stroke_width // 2, outer_top - stroke_width // 2, outer_right + stroke_width // 2, outer_top + stroke_width // 2],
        [outer_left - stroke_width // 2, outer_bottom - stroke_width // 2, outer_left + stroke_width // 2, outer_bottom + stroke_width // 2],
    ]
    for corner in frame_corners:
        draw.ellipse(corner, fill=stroke_color)

    block_rect = [
        int(size * 0.54),
        int(size * 0.45),
        int(size * 0.84),
        int(size * 0.77),
    ]
    draw.rounded_rectangle(block_rect, radius=stroke_radius, fill=stroke_color)
    return icon


def make_menubar_icon(size: int) -> Image.Image:
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(icon)
    left = [int(size * 0.08), int(size * 0.18), int(size * 0.42), int(size * 0.78)]
    right = [int(size * 0.58), int(size * 0.18), int(size * 0.92), int(size * 0.78)]
    seam = [int(size * 0.47), int(size * 0.13), int(size * 0.53), int(size * 0.83)]

    draw.rounded_rectangle(left, radius=max(2, size // 8), fill=(255, 255, 255, 255))
    draw.rounded_rectangle(right, radius=max(2, size // 8), fill=(255, 255, 255, 210))
    draw.rounded_rectangle(seam, radius=max(1, size // 12), fill=(255, 255, 255, 160))
    draw.rounded_rectangle(
        [int(size * 0.16), int(size * 0.86), int(size * 0.84), int(size * 0.94)],
        radius=max(1, size // 18),
        fill=(255, 255, 255, 255),
    )
    return icon


def overwrite(base_icon: Image.Image, destination: Path, flatten: bool = False) -> None:
    with Image.open(destination) as existing:
        target_size = existing.size
    resized = base_icon.resize(target_size, Image.Resampling.LANCZOS)
    if flatten:
        flattened = Image.new("RGB", target_size, (255, 255, 255))
        flattened.paste(resized, mask=resized.getchannel("A") if "A" in resized.getbands() else None)
        resized = flattened
    resized.save(destination)


def write_preview(base_icon: Image.Image) -> None:
    preview_dir = ROOT / "SmokeTest"
    preview_dir.mkdir(parents=True, exist_ok=True)
    preview_path = preview_dir / "app_icon_black_silver_preview.png"
    preview = Image.new("RGBA", (1366, 768), (241, 241, 243, 255))
    card = Image.new("RGBA", preview.size, (0, 0, 0, 0))
    card_draw = ImageDraw.Draw(card)
    card_draw.rounded_rectangle([183, 96, 1183, 672], radius=42, fill=(255, 255, 255, 255))
    card_draw.rounded_rectangle([183, 96, 1183, 672], radius=42, outline=(220, 220, 224, 255), width=2)
    preview.alpha_composite(card)
    large = base_icon.resize((360, 360), Image.Resampling.LANCZOS)
    preview.alpha_composite(large, dest=(503, 154))
    preview.save(preview_path)


def cleanup_unassigned_assets() -> None:
    for path in [
        ROOT / "Resources/Mac/Assets.xcassets/AppIcon.appiconset/icon-64.png",
        ROOT / "Resources/Mac/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
    ]:
        if path.exists():
            path.unlink()


def main() -> None:
    mac_appicon_dir = ROOT / "Resources/Mac/Assets.xcassets/AppIcon.appiconset"
    ipad_asset_dir = ROOT / "Resources/iPad/Assets.xcassets/AppIcon.appiconset"
    ipad_icons_dir = ROOT / "Resources/iPad/AppIcons"
    menubar_dir = ROOT / "Resources/Mac/Assets.xcassets/MenuBarMark.imageset"

    cleanup_unassigned_assets()

    base_icon = make_app_icon(1024)

    for file_name in MAC_APPICON_FILES:
        overwrite(base_icon, mac_appicon_dir / file_name, flatten=True)

    for file_name in IOS_ASSET_FILES:
        overwrite(base_icon, ipad_asset_dir / file_name, flatten=True)

    for file_name in IOS_EXPORT_FILES:
        overwrite(base_icon, ipad_icons_dir / file_name, flatten=True)

    for file_name in ("menubar-mark.png", "menubar-mark@2x.png"):
        overwrite(make_menubar_icon(256), menubar_dir / file_name)

    write_preview(base_icon)


if __name__ == "__main__":
    main()
