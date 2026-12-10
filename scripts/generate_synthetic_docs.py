from pathlib import Path
import arabic_reshaper
from bidi.algorithm import get_display
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

# Generates eleven synthetic demonstration documents for ocr benchmarking.
OUTPUT_DIR = Path(__file__).resolve().parent.parent / "docs" / "test_dataset"
WIDTH = 1200
HEIGHT = 1600
STAMP_TEXT = "SPECIMEN FICTIF — DÉMONSTRATION"


# Reshapes arabic characters and applies bidirectional ordering for pillow.
def shape_arabic(text: str) -> str:
    return get_display(arabic_reshaper.reshape(text))


# Loads a truetype font with a safe default fallback.
def load_font(size: int, bold: bool = False) -> ImageFont.ImageFont:
    candidates = [
        "C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
        if bold
        else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for path in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


# Draws a structured synthetic document with header, table rows, and specimen stamp.
def render_document(
    title: str,
    subtitle: str,
    rows: list[tuple[str, str]],
    accent_color: tuple[int, int, int] = (15, 76, 129),
    extra_lines: list[str] | None = None,
) -> Image.Image:
    image = Image.new("RGB", (WIDTH, HEIGHT), (250, 250, 248))
    draw = ImageDraw.Draw(image)

    title_font = load_font(44, bold=True)
    subtitle_font = load_font(28, bold=False)
    label_font = load_font(28, bold=True)
    value_font = load_font(30, bold=False)
    stamp_font = load_font(30, bold=True)

    # Draws the top header banner and specimen stamp.
    draw.rectangle([40, 40, WIDTH - 40, 220], fill=accent_color)
    draw.text((70, 70), title, fill=(255, 255, 255), font=title_font)
    draw.text((70, 140), subtitle, fill=(225, 235, 245), font=subtitle_font)

    draw.rectangle([40, 245, WIDTH - 40, 315], fill=(255, 243, 205), outline=(217, 119, 6), width=3)
    draw.text((70, 263), STAMP_TEXT, fill=(146, 64, 14), font=stamp_font)

    # Draws the table grid for field labels and values.
    top = 350
    row_height = 110
    for index, (label, value) in enumerate(rows):
        y0 = top + index * row_height
        y1 = y0 + row_height
        fill = (255, 255, 255) if index % 2 == 0 else (243, 246, 250)
        draw.rectangle([40, y0, WIDTH - 40, y1], fill=fill, outline=(180, 190, 200), width=2)
        draw.line([430, y0, 430, y1], fill=(180, 190, 200), width=2)
        draw.text((65, y0 + 36), label, fill=(45, 55, 72), font=label_font)
        draw.text((460, y0 + 34), value, fill=(15, 23, 42), font=value_font)

    if extra_lines:
        y_cursor = top + len(rows) * row_height + 40
        for line in extra_lines:
            draw.text((65, y_cursor), line, fill=(55, 65, 81), font=value_font)
            y_cursor += 50

    draw.text(
        (70, HEIGHT - 90),
        f"{STAMP_TEXT} — Données fictives pour tests OCR uniquement",
        fill=(100, 116, 139),
        font=subtitle_font,
    )
    return image


# Builds and saves all ten synthetic test images into the dataset folder.
def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    docs: dict[str, Image.Image] = {
        "doc_01_attestation_net_wafa.png": render_document(
            "ATTESTATION D'ASSURANCE AUTOMOBILE",
            "Wafa Assurance (Démo)",
            [
                ("Compagnie", "Wafa Assurance (Démo)"),
                ("Police", "POL-2026-88412"),
                ("Date de début", "01/03/2026"),
                ("Date de fin", "28/02/2027"),
                ("Immatriculation", "45821-A-26"),
            ],
        ),
        "doc_02_attestation_net_allianz.png": render_document(
            "ATTESTATION D'ASSURANCE AUTOMOBILE",
            "Allianz Maroc (Démo)",
            [
                ("Compagnie", "Allianz Maroc (Démo)"),
                ("Police", "ALZ-99301-MA"),
                ("Date de début", "15/06/2026"),
                ("Date de fin", "14/06/2027"),
                ("Immatriculation", "12094-B-6"),
            ],
            accent_color=(0, 55, 129),
        ),
        "doc_03_attestation_atlantasanad.png": render_document(
            "ATTESTATION D'ASSURANCE AUTOMOBILE",
            "AtlantaSanad (Démo)",
            [
                ("Compagnie", "AtlantaSanad (Démo)"),
                ("Police", "ATL-2026-4410"),
                ("Date de début", "2026-01-10"),
                ("Date de fin", "2027-01-09"),
                ("Immatriculation", "78310-D-1"),
            ],
            accent_color=(20, 83, 45),
        ),
        "doc_04_attestation_expiring.png": render_document(
            "ATTESTATION D'ASSURANCE AUTOMOBILE",
            "Sanlam Maroc (Démo)",
            [
                ("Compagnie", "Sanlam Maroc (Démo)"),
                ("Police", "SLM-77219"),
                ("Date de début", "01/01/2026"),
                ("Date de fin", "25/12/2026"),
                ("Immatriculation", "33490-H-33"),
            ],
            accent_color=(3, 105, 161),
        ),
        "doc_05_carte_grise_dacia.png": render_document(
            "CERTIFICAT D'IMMATRICULATION",
            "Carte Grise — Véhicule Particulier",
            [
                ("Immatriculation", "51902-A-26"),
                ("Marque", "Dacia"),
                ("Modèle", "Sandero"),
                ("Année", "2023"),
                ("VIN", "UU15SDN4567890123"),
            ],
            accent_color=(51, 65, 85),
        ),
        "doc_06_carte_grise_renault.png": render_document(
            "CERTIFICAT D'IMMATRICULATION",
            "Carte Grise — Véhicule Particulier",
            [
                ("Immatriculation", "88214-B-6"),
                ("Marque", "Renault"),
                ("Modèle", "Clio"),
                ("Année", "2022"),
                ("VIN", "VF1RJA00987654321"),
            ],
            accent_color=(51, 65, 85),
        ),
        "doc_07_carte_grise_hyundai.png": render_document(
            "CERTIFICAT D'IMMATRICULATION",
            "Carte Grise — Véhicule Particulier",
            [
                ("Immatriculation", "19405-E-1"),
                ("Marque", "Hyundai"),
                ("Modèle", "Tucson"),
                ("Année", "2024"),
                ("VIN", "KMHJ3814MPU112233"),
            ],
            accent_color=(51, 65, 85),
        ),
        "doc_08_bilingue_fr_ar_carte_grise.png": render_document(
            "CERTIFICAT D'IMMATRICULATION",
            "Carte Grise Bilingue FR / AR",
            [
                ("Immatriculation", "64210-A-26"),
                ("Marque", "Peugeot"),
                ("Modèle", "208"),
                ("Année", "2021"),
                ("VIN", "VR3UPHMZ8M1234567"),
            ],
            accent_color=(51, 65, 85),
            extra_lines=[
                shape_arabic("الاسم الكامل: أمين بناني"),
                shape_arabic("العنوان: الدار البيضاء"),
            ],
        ),
    }

    # Generates the ninety-degree clockwise rotated attestation.
    rotated_source = render_document(
        "ATTESTATION D'ASSURANCE AUTOMOBILE",
        "Wafa Assurance (Démo)",
        [
            ("Compagnie", "Wafa Assurance (Démo)"),
            ("Police", "POL-2026-55109"),
            ("Date de début", "01/09/2026"),
            ("Date de fin", "31/08/2027"),
        ],
    )
    docs["doc_09_rotated_90_attestation.png"] = rotated_source.rotate(
        -90, expand=True
    )

    # Generates the blurred low-contrast carte grise for fallback testing.
    blurry_source = render_document(
        "CERTIFICAT D'IMMATRICULATION",
        "Carte Grise — Faible contraste",
        [
            ("Immatriculation", "90112-B-15"),
            ("Marque", "Volkswagen"),
            ("Modèle", "Golf"),
            ("Année", "2020"),
            ("VIN", "WVWZZZAUZLP009988"),
        ],
        accent_color=(120, 120, 120),
    )
    blurry = blurry_source.filter(ImageFilter.GaussianBlur(radius=4.5))
    blurry = ImageEnhance.Contrast(blurry).enhance(0.45)
    docs["doc_10_blurry_low_contrast.png"] = blurry

    # Generates the full arabic attestation with right-aligned columns.
    ar_image = Image.new("RGB", (WIDTH, HEIGHT), (250, 250, 248))
    ar_draw = ImageDraw.Draw(ar_image)
    ar_title_font = load_font(42, bold=True)
    ar_stamp_font = load_font(30, bold=True)
    ar_text_font = load_font(30, bold=False)

    ar_draw.rectangle([40, 40, WIDTH - 40, 200], fill=(15, 76, 129))
    ar_draw.text(
        (WIDTH - 70, 95),
        shape_arabic("شهادة التأمين على السيارات"),
        fill=(255, 255, 255),
        font=ar_title_font,
        anchor="rm",
    )
    ar_draw.rectangle(
        [40, 230, WIDTH - 40, 300],
        fill=(255, 243, 205),
        outline=(217, 119, 6),
        width=3,
    )
    ar_draw.text(
        (WIDTH - 70, 265),
        shape_arabic("نموذج تجريبي — للأغراض الاختبارية فقط"),
        fill=(146, 64, 14),
        font=ar_stamp_font,
        anchor="rm",
    )

    ar_rows = [
        ("شركة التأمين", "وفاء للتأمين (تجريبي)"),
        ("رقم البوليصة", "POL-AR-2026-901"),
        ("تاريخ البداية", "01/04/2026"),
        ("تاريخ الانتهاء", "31/03/2027"),
        ("رقم التسجيل", "14520-أ-26"),
    ]
    top = 340
    row_height = 110
    for idx, (label, value) in enumerate(ar_rows):
        y0 = top + idx * row_height
        y1 = y0 + row_height
        fill = (255, 255, 255) if idx % 2 == 0 else (243, 246, 250)
        ar_draw.rectangle(
            [40, y0, WIDTH - 40, y1],
            fill=fill,
            outline=(180, 190, 200),
            width=2,
        )
        ar_draw.line([770, y0, 770, y1], fill=(180, 190, 200), width=2)
        ar_draw.text(
            (WIDTH - 65, y0 + 55),
            shape_arabic(label),
            fill=(45, 55, 72),
            font=ar_text_font,
            anchor="rm",
        )
        ar_draw.text(
            (740, y0 + 55),
            shape_arabic(value),
            fill=(15, 23, 42),
            font=ar_text_font,
            anchor="rm",
        )

    docs["doc_11_full_arabic_attestation.png"] = ar_image

    for filename, img in docs.items():
        img.save(OUTPUT_DIR / filename, format="PNG")
        print(f"Generated {filename}")


if __name__ == "__main__":
    main()
