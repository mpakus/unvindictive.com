"""Generate the three training layouts from lib/targets.dart with ReportLab.

Run from the project root. Set TARGET_FONT_DIR to a directory containing
Arial.ttf and Arial Bold.ttf on systems without the standard macOS fonts.
"""

import os
from math import sqrt
from pathlib import Path

from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas


SIZE = 170
LEFT = (A4[0] / mm - SIZE) / 2
TOP = (A4[1] / mm - SIZE) / 2
MID_X = LEFT + SIZE / 2
MID_Y = TOP + SIZE / 2
DARK, LIGHT = 0, 1
STROKE = SIZE * .002
LAYOUTS = (
    ('Rings', '170 mm outer diameter', 'Ten rings, each 8.5 mm wide. Scores increase from 1 at the edge to 10 at the center.'),
    ('4 centers', '170 mm frame width', 'Four circles, each 76.5 mm across, with ten equal rings per circle.'),
    ('Zones', '170 mm frame width', 'The three octagonal zones score 10, 7 and 4 points from the center out.'),
)


def text(pdf, x, y, title, size, *, bold=False, align='left', gray=DARK):
    font = 'Bold' if bold else 'Regular'
    width = pdfmetrics.stringWidth(title, font, size) / mm
    x -= {'left': 0, 'right': width, 'center': width / 2}[align]
    pdf.setFont(font, size)
    pdf.setFillGray(gray)
    pdf.drawString(x * mm, A4[1] - y * mm, title)


def segment(pdf, x, y, xx, yy, width=.3, gray=DARK):
    pdf.setLineWidth(width * mm)
    pdf.setStrokeGray(gray)
    pdf.line(x * mm, A4[1] - y * mm, xx * mm, A4[1] - yy * mm)


def caption(pdf, score, x, y, radius, gray):
    # The cap height of the numerals is about 72 percent of their font size.
    height = radius * .06
    text(pdf, x, y + height * .36, str(score), height * mm,
         bold=True, align='center', gray=gray)


def rings(pdf, cx, cy, radius):
    x, y = cx * mm, A4[1] - cy * mm
    step = radius / 10
    # Place the outermost ink entirely inside the specified diameter.
    for r, gray in [(radius, DARK), (radius - STROKE, LIGHT), (5 * step, DARK)]:
        pdf.setFillGray(gray)
        pdf.circle(x, y, r * mm, stroke=0, fill=1)
    pdf.setLineWidth(STROKE * mm)
    for i in range(1, 11):
        if i not in (5, 10):
            pdf.setStrokeGray(LIGHT if i < 5 else DARK)
            pdf.circle(x, y, i * step * mm)
        position = cx if i == 1 else cx + (i - .5) * step
        caption(pdf, 11 - i, position, cy, radius, LIGHT if i <= 5 else DARK)


def zones(pdf):
    pdf.setLineWidth(STROKE * mm)
    pdf.setFillGray(DARK)
    pdf.setStrokeGray(DARK)
    for score, fraction in [(10, .15), (7, .30), (4, .48)]:
        radius = SIZE * fraction
        k = radius * (sqrt(2) - 1)
        path = pdf.beginPath()
        path.moveTo((MID_X - k) * mm, (MID_Y - radius) * mm)
        for x, y in [(k, -radius), (radius, -k), (radius, k), (k, radius),
                     (-k, radius), (-radius, k), (-radius, -k)]:
            path.lineTo((MID_X + x) * mm, (MID_Y + y) * mm)
        path.close()
        pdf.drawPath(path, fill=int(score == 10), stroke=int(score != 10))
        x = MID_X if score == 10 else MID_X + radius - .08 * SIZE
        caption(pdf, score, x, MID_Y, SIZE / 2, LIGHT if score == 10 else DARK)


def registration(pdf):
    # Corner centres mark the square that maps to the camera's crop.
    for x, dx in [(LEFT, 1), (LEFT + SIZE, -1)]:
        for y, dy in [(TOP, 1), (TOP + SIZE, -1)]:
            segment(pdf, x, y - .6 * dy, x, y + 9 * dy, 1.2)
            segment(pdf, x, y, x + 9 * dx, y, 1.2)
        segment(pdf, x - 6 * dx, MID_Y, x - 2 * dx, MID_Y, .65)
    for y, dy in [(TOP, 1), (TOP + SIZE, -1)]:
        segment(pdf, MID_X, y - 6 * dy, MID_X, y - 2 * dy, .65)


def scale_check(pdf):
    segment(pdf, LEFT, 248, LEFT + SIZE, 248, .25, .6)
    text(pdf, LEFT, 258, 'Print scale', 14, bold=True)
    text(pdf, LEFT, 266, 'Print on A4 at 100% with scaling off. Check the line below with a ruler.', 11)
    text(pdf, MID_X, 276, '100 mm', 10, align='center', bold=True)
    segment(pdf, MID_X - 50, 279, MID_X + 50, 279, .45)
    for i in range(11):
        x = MID_X - 50 + i * 10
        end = i in (0, 10)
        height = 4 if end else 2 if i != 5 else 2.6
        segment(pdf, x, 279 - height, x, 279.2, .45 if end else .25)


def main():
    font_dir = Path(os.getenv('TARGET_FONT_DIR', '/System/Library/Fonts/Supplemental'))
    pdfmetrics.registerFont(TTFont('Regular', str(font_dir / 'Arial.ttf')))
    pdfmetrics.registerFont(TTFont('Bold', str(font_dir / 'Arial Bold.ttf')))
    output = Path('output/pdf/training-sheets.pdf')
    output.parent.mkdir(exist_ok=True, parents=True)
    pdf = canvas.Canvas(str(output), pagesize=A4, invariant=1)
    pdf.setTitle('Training targets | 170 mm frame')
    pdf.setAuthor('Unvindictive')
    pdf.setCreator('Unvindictive')
    pdf.setSubject('Printable A4 targets for testing hit detection and scoring')
    for i, (title, dimension, hint) in enumerate(LAYOUTS, 1):
        text(pdf, LEFT, 17, 'PRACTICE TARGETS', 9, bold=True)
        text(pdf, LEFT + SIZE, 17, f'0{i}   /   03', 9, align='right', bold=True)
        segment(pdf, LEFT, 21, LEFT + SIZE, 21, .45)
        text(pdf, LEFT, 34, title, 25, bold=True)
        text(pdf, LEFT + SIZE, 34, dimension, 12, align='right', bold=True)
        text(pdf, LEFT, 43, hint, 11)
        text(pdf, LEFT, 49, f'Select “{title}” in the app and align the frame with the corner marks.', 11)
        registration(pdf)
        if i == 1:
            rings(pdf, MID_X, MID_Y, SIZE / 2)
        elif i == 2:
            for x in (.25, .75):
                for y in (.25, .75):
                    rings(pdf, LEFT + x * SIZE, TOP + y * SIZE, .225 * SIZE)
        else:
            zones(pdf)
        scale_check(pdf)
        pdf.showPage()
    pdf.save()


if __name__ == '__main__':
    main()
