#!/usr/bin/env python3
"""Compose localized App Store previews from generated plates and real UI captures."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets" / "app-store"
CANVAS_SIZE = (2880, 1800)
SCREENSHOT_SIZE = (2360, 1328)
SCREENSHOT_ORIGIN = (260, 354)

EN_DISPLAY_FONT = "/Library/Fonts/SF-Pro-Display-Semibold.otf"
EN_TEXT_FONT = "/Library/Fonts/SF-Pro-Text-Regular.otf"
ZH_FONT = "/System/Library/Fonts/Hiragino Sans GB.ttc"


PREVIEWS = {
    "en": [
        (
            "Every app. Right where you expect it.",
            "A spacious launcher that remembers your layout.",
            "source-en-home.jpg",
        ),
        (
            "Search once. Launch instantly.",
            "Type, select, and open without leaving the keyboard.",
            "source-en-search.jpg",
        ),
        (
            "Folders that feel at home.",
            "Group apps, rename folders, and move items freely.",
            "source-en-folder.jpg",
        ),
        (
            "Move at keyboard speed.",
            "Navigate apps and pages with arrows, Tab, and Return.",
            "source-en-home.jpg",
        ),
    ],
    "zh": [
        (
            "所有应用，都在熟悉的位置",
            "宽松清晰的网格，始终记住你的布局。",
            "source-zh-home.jpg",
        ),
        (
            "即时搜索，快速启动",
            "输入、选择、打开，全程无需离开键盘。",
            "source-zh-search.jpg",
        ),
        (
            "文件夹，整理得恰到好处",
            "自由分组、改名，并在主页面与文件夹之间移动。",
            "source-zh-folder.jpg",
        ),
        (
            "用键盘快速穿梭",
            "方向键选择，Tab 切换，Command 左右翻页。",
            "source-zh-home.jpg",
        ),
    ],
}


def fitted_background(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGB")
    image = ImageOps.fit(image, CANVAS_SIZE, method=Image.Resampling.LANCZOS)
    veil = Image.new("RGBA", CANVAS_SIZE, (4, 9, 13, 38))
    return Image.alpha_composite(image.convert("RGBA"), veil)


def rounded_screenshot(path: Path) -> Image.Image:
    screenshot = Image.open(path).convert("RGB")
    screenshot = ImageOps.fit(
        screenshot,
        SCREENSHOT_SIZE,
        method=Image.Resampling.LANCZOS,
    )

    mask = Image.new("L", SCREENSHOT_SIZE, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, SCREENSHOT_SIZE[0] - 1, SCREENSHOT_SIZE[1] - 1),
        radius=30,
        fill=255,
    )
    result = screenshot.convert("RGBA")
    result.putalpha(mask)
    return result


def centered_text(draw: ImageDraw.ImageDraw, text: str, y: int, font: ImageFont.FreeTypeFont, fill: str) -> None:
    bounds = draw.textbbox((0, 0), text, font=font)
    width = bounds[2] - bounds[0]
    draw.text(((CANVAS_SIZE[0] - width) / 2, y), text, font=font, fill=fill)


def compose(locale: str, index: int, title: str, subtitle: str, source: str) -> None:
    background = fitted_background(ASSETS / f"background-{index:02d}.png")

    shadow = Image.new("RGBA", CANVAS_SIZE, (0, 0, 0, 0))
    shadow_draw = ImageDraw.Draw(shadow)
    x, y = SCREENSHOT_ORIGIN
    shadow_draw.rounded_rectangle(
        (x - 14, y + 8, x + SCREENSHOT_SIZE[0] + 14, y + SCREENSHOT_SIZE[1] + 30),
        radius=42,
        fill=(0, 0, 0, 150),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    background = Image.alpha_composite(background, shadow)
    background.alpha_composite(rounded_screenshot(ASSETS / source), SCREENSHOT_ORIGIN)

    border = ImageDraw.Draw(background)
    border.rounded_rectangle(
        (
            x - 1,
            y - 1,
            x + SCREENSHOT_SIZE[0],
            y + SCREENSHOT_SIZE[1],
        ),
        radius=31,
        outline=(255, 255, 255, 62),
        width=2,
    )

    if locale == "zh":
        title_font = ImageFont.truetype(ZH_FONT, 84, index=0)
        subtitle_font = ImageFont.truetype(ZH_FONT, 38, index=0)
    else:
        title_font = ImageFont.truetype(EN_DISPLAY_FONT, 86)
        subtitle_font = ImageFont.truetype(EN_TEXT_FONT, 38)

    centered_text(border, title, 86, title_font, "#FFFFFF")
    centered_text(border, subtitle, 208, subtitle_font, "#C8D1D7")

    output = ASSETS / f"preview-{locale}-{index:02d}-{['home', 'search', 'folders', 'keyboard'][index - 1]}.png"
    background.convert("RGB").save(output, "PNG", optimize=True)


def main() -> None:
    for locale, previews in PREVIEWS.items():
        for index, (title, subtitle, source) in enumerate(previews, start=1):
            compose(locale, index, title, subtitle, source)


if __name__ == "__main__":
    main()
