"""Pegel-Symbol: drei Fader wie am Mischpult, der höchste Knopf in Orange.
Erzeugt Logo/*.svg und Ressourcen/Pegel.icns:  python3 Logo/logo.py
Braucht chrome-headless-shell im PATH oder den Pfad zu einem Chrome in der Variable CHROME.
"""
import math
import os
import shutil
import subprocess
import tempfile

HIER = os.path.dirname(os.path.abspath(__file__))
PROJEKT = os.path.dirname(HIER)
CHROME = os.environ.get("CHROME", "chrome-headless-shell")

TINTE, PAPIER, LINIE, ORANGE = "#0F0F0F", "#FBFBF9", "#E6E5E0", "#FF4D1F"


def zeichen(cx, cy, d, klein=False):
    """d = Kantenlänge. Gleiches Raster wie das Menüleisten-Zeichen (100 Einheiten, y nach oben).
    Klein (bis 32 px): kräftigere Schienen, damit nichts zuläuft."""
    u = d / 100
    schiene, knopf_b, knopf_h = (8, 26, 17) if klein else (6.5, 26, 16)
    teile = []
    for i, y in enumerate((18, -14, 6)):
        x = -36 + i * 36
        teile.append(f'<rect x="{cx+(x-schiene/2)*u:.2f}" y="{cy-46*u:.2f}" width="{schiene*u:.2f}" height="{92*u:.2f}" fill="{TINTE}"/>')
        farbe = ORANGE if y == 18 else TINTE
        teile.append(f'<rect x="{cx+(x-knopf_b/2)*u:.2f}" y="{cy-(y+knopf_h/2)*u:.2f}" width="{knopf_b*u:.2f}" '
                     f'height="{knopf_h*u:.2f}" fill="{farbe}"/>')
    return "".join(teile)


def squircle(mitte=512, a=412, n=5, schritte=720):
    """Superellipse wie die Mac-Symbolform, 824 px auf 1024."""
    punkte = []
    for i in range(schritte):
        t = 2 * math.pi * i / schritte
        c, s = math.cos(t), math.sin(t)
        punkte.append((mitte + a * math.copysign(abs(c) ** (2 / n), c), mitte + a * math.copysign(abs(s) ** (2 / n), s)))
    return "M" + "L".join(f"{x:.2f},{y:.2f}" for x, y in punkte) + "Z"


def symbol(klein=False):
    form = squircle()
    anteil = 0.72 if klein else 0.62
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
        '<defs><filter id="s" x="-10%" y="-10%" width="120%" height="125%">'
        '<feDropShadow dx="0" dy="8" stdDeviation="10" flood-color="#000" flood-opacity="0.22"/></filter></defs>'
        f'<path d="{form}" fill="{PAPIER}" filter="url(#s)"/>'
        f'<path d="{form}" fill="none" stroke="{LINIE}" stroke-width="3"/>'
        f'{zeichen(512, 512, 824 * anteil, klein)}</svg>'
    )


def png(svg, ziel):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write(svg)
    subprocess.run([CHROME, "--headless=new", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--default-background-color=00000000", "--window-size=1024,1024",
                    f"--screenshot={ziel}", f"file://{f.name}"], check=True, capture_output=True)
    os.unlink(f.name)


if __name__ == "__main__":
    for name, klein in (("pegel-symbol", False), ("pegel-symbol-klein", True)):
        with open(os.path.join(HIER, f"{name}.svg"), "w") as f:
            f.write(symbol(klein))
    with open(os.path.join(HIER, "pegel-zeichen.svg"), "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">{zeichen(50, 50, 100)}</svg>')

    arbeit = tempfile.mkdtemp()
    gross, klein = os.path.join(arbeit, "gross.png"), os.path.join(arbeit, "klein.png")
    png(symbol(False), gross)
    png(symbol(True), klein)
    satz = os.path.join(arbeit, "Pegel.iconset")
    os.mkdir(satz)
    for punkte in (16, 32, 128, 256, 512):
        for faktor in (1, 2):
            px = punkte * faktor
            quelle = klein if px <= 64 else gross
            endung = "" if faktor == 1 else "@2x"
            subprocess.run(["sips", "-z", str(px), str(px), quelle, "--out",
                            os.path.join(satz, f"icon_{punkte}x{punkte}{endung}.png")], check=True, capture_output=True)
    os.makedirs(os.path.join(PROJEKT, "Ressourcen"), exist_ok=True)
    subprocess.run(["iconutil", "-c", "icns", satz, "-o", os.path.join(PROJEKT, "Ressourcen", "Pegel.icns")], check=True)
    shutil.copy(gross, os.path.join(HIER, "pegel-symbol-1024.png"))
    shutil.rmtree(arbeit)
    print("Ressourcen/Pegel.icns")
