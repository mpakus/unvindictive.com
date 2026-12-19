"""Generate the two A4 pages used to check image detail at 10 m."""

import os
from pathlib import Path

from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

INK = '#15202E'
MUTED = '#435368'
ACCENT = '#114EAB'
BLACK = '#000000'


def draw_page(pdf, marked):
    def box(x, y, width, height, fill):
        pdf.setFillColor(HexColor(fill))
        pdf.rect(x * mm, A4[1] - (y + height) * mm, width * mm, height * mm, fill=1, stroke=0)

    def line(x, y, x2, y2, color='#ABB7C7', width=.22):
        pdf.setLineWidth(width * mm)
        pdf.setStrokeColor(HexColor(color))
        pdf.line(x * mm, A4[1] - y * mm, x2 * mm, A4[1] - y2 * mm)

    def label(x, y, value, size, bold=False, color=INK, align='left'):
        font = 'Bold' if bold else 'Regular'
        width = pdfmetrics.stringWidth(value, font, size) / mm
        left = x - {'left': 0, 'center': .5, 'right': 1}[align] * width
        assert left > 10 and left + width < 200, value
        pdf.setFillColor(HexColor(color))
        pdf.setFont(font, size)
        pdf.drawString(left * mm, A4[1] - y * mm, value)

    box(15, 12, 5, 5, ACCENT)
    label(23, 16, 'CAMERA TEST     /     10 m', 9, True, ACCENT)
    label(195, 16, 'SHEET 2   /   WITH DOTS' if marked else 'SHEET 1   /   NO DOTS',
          9, True, ACCENT, 'right')
    line(15, 21, 195, 21, ACCENT, .45)
    label(15, 33, 'What can your camera see at 10 m?', 24, True)
    label(15, 41, 'Print both pages on separate A4 sheets at 100% scale. Check the line below with a ruler.', 10.6)
    label(15, 46.5, 'Mount your phone 10 m away. Record each sheet in the same position, keeping the lighting,', 10.6)
    label(15, 52, 'focus and zoom unchanged.', 10.6)

    # Only the dots change inside the four registration marks.
    for x in (15, 188):
        for y in (60, 198):
            box(x, y, 7, 7, BLACK)
    columns = [(61, 4.5), (112, 5.6), (163, 9)]
    for x, diameter in columns:
        label(x, 68, f'{diameter} mm', 14, True, INK, 'center')
    for y, color, background, fg, bg in [
        (91, 'Black', 'on white', BLACK, '#FFFFFF'),
        (132, 'White', 'on black', '#FFFFFF', '#101010'),
        (173, 'Gray', 'on dark', '#474747', '#242424'),
    ]:
        label(18, y - .5, color, 9.5, True)
        label(18, y + 4, background, 9.5, False, MUTED)
        if y == 91:
            box(37, y - 17, 150, 34, '#262626')
            box(37.3, y - 16.7, 149.4, 33.4, bg)
        else:
            box(37, y - 17, 150, 34, bg)
        if marked:
            pdf.setFillColor(HexColor(fg))
            for x, diameter in columns:
                pdf.circle(x * mm, A4[1] - y * mm, diameter * mm / 2, fill=1, stroke=0)

    label(112, 202, '100 mm', 10.5, True, INK, 'center')
    line(62, 205, 162, 205, BLACK, .45)
    for i in range(11):
        tick = 4 if i in (0, 10) else (2.8 if i == 5 else 1.8)
        line(62 + 10 * i, 205 - tick, 62 + 10 * i, 205.2, BLACK, .45 if i in (0, 10) else .28)

    line(15, 215, 195, 215)
    label(15, 226, 'How to read the results', 16, True)
    label(15, 234, 'Compare the original video frames. Sheet 1 has three blank rows. Sheet 2 has three dots per row.', 10.5)
    label(15, 239.6, 'Write down the smallest dot diameter you can see against each background.', 10.5)
    for x, heading in zip((15, 77, 139), ('White background', 'Black background', 'Dark background')):
        label(x, 251, heading, 9.3, True, ACCENT)
        line(x, 261, x + 43, 261, MUTED, .24)
        label(x + 46, 261, 'mm', 9.5, False, MUTED)
    label(15, 273, 'To estimate dot size in pixels, multiply the length of the 100 mm line in pixels by the dot diameter in mm', 9.3, False, MUTED)
    label(15, 278, 'and divide by 100. A visible printed dot does not guarantee detection of an actual hole.', 9.3, False, MUTED)
    pdf.showPage()


def main():
    font_dir = Path(os.getenv('TARGET_FONT_DIR', '/System/Library/Fonts/Supplemental'))
    pdfmetrics.registerFont(TTFont('Regular', str(font_dir / 'Arial.ttf')))
    pdfmetrics.registerFont(TTFont('Bold', str(font_dir / 'Arial Bold.ttf')))
    output = Path('output/pdf/camera-test-10m.pdf')
    output.parent.mkdir(exist_ok=True, parents=True)
    pdf = Canvas(str(output), pagesize=A4, invariant=1)
    pdf.setTitle('Camera test at 10 m | A4 reference sheets')
    pdf.setAuthor('Unvindictive')
    pdf.setCreator('Unvindictive')
    pdf.setSubject('Checking detail and contrast in camera frames')
    for marked in (False, True):
        draw_page(pdf, marked)
    pdf.save()


if __name__ == '__main__':
    main()
