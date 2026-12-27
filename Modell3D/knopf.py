"""Baut den Drehknopf für Pegel in Blender und rendert ihn mit Cycles.

    blender -b --python-exit-code 1 -P Modell3D/knopf.py        schreibt Ressourcen/knopf-tinte.png und knopf-papier.png
    blender -b --python-exit-code 1 -P Modell3D/knopf.py -- symbol     schreibt Logo/knopf-gross.png für das App-Symbol

Das Licht steht still, nur der Knopf dreht. Der Körper sieht darum nach jeder Rille wieder gleich aus: BILDER Bilder über
eine Rille genügen für jede Stellung. Strich und Skala zeichnet die App (Quellen/Knopf.swift).
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Vector

HIER = os.path.dirname(os.path.abspath(__file__))
RILLEN, BILDER = 48, 10         # gleich wie in Quellen/Knopf.swift
PUNKT, RADIUS = 100, 34         # Bildkante und Knopfradius in Punkten, Bild in doppelter Auflösung

# Profil von aussen unten nach innen oben: Radius, Höhe, Rillentiefe, Fase, Stoff der Fläche danach
PROFIL = [
    (1.000, 0.000, 0.000, 0.000, 0),
    (1.000, 0.090, 0.000, 0.025, 0),
    (0.950, 0.110, 0.000, 0.010, 0),
    (0.945, 0.150, 0.027, 0.012, 0),
    (0.850, 0.600, 0.024, 0.030, 0),
    (0.815, 0.655, 0.000, 0.012, 1),
    (0.770, 0.690, 0.000, 0.014, 2),
    (0.735, 0.668, 0.000, 0.020, 2),
    (0.000, 0.640, 0.000, 0.000, 2),
]

# Farbe, Rauheit Körper / Fase / Deckfläche
STOFFE = {
    "tinte": ((0.040, 0.040, 0.041), 0.42, 0.22, 0.38),
    "papier": ((0.78, 0.775, 0.76), 0.44, 0.34, 0.38),
}


def profil():
    """Ecken als kleine Bögen: Erst die Fasen fangen das Licht."""
    aus = []
    for i, (r, z, k, f, s) in enumerate(PROFIL):
        if f == 0 or i in (0, len(PROFIL) - 1):
            aus.append((r, z, k, s))
            continue
        p = np.array([r, z, k])
        vor, nach = np.array(PROFIL[i - 1][:3]) - p, np.array(PROFIL[i + 1][:3]) - p
        a = p + vor * min(0.45, f / np.linalg.norm(vor[:2]))
        b = p + nach * min(0.45, f / np.linalg.norm(nach[:2]))
        for j in range(7):
            t = j / 6
            q = (1 - t) ** 2 * a + 2 * t * (1 - t) * p + t * t * b
            aus.append((*q, PROFIL[i - 1][4] if j < 3 else s))
    return aus


def stoff(name, farbe, rau, gebuerstet=0.0):
    s = bpy.data.materials.new(name)
    s.use_nodes = True
    k, v = s.node_tree.nodes, s.node_tree.links
    b = k["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*farbe, 1)
    b.inputs["Metallic"].default_value = 1.0
    b.inputs["Roughness"].default_value = rau
    if gebuerstet:
        t = k.new("ShaderNodeTangent")
        t.direction_type, t.axis = "RADIAL", "Z"
        b.inputs["Anisotropic"].default_value = gebuerstet
        v.new(t.outputs[0], b.inputs["Tangent"])
    return s


def knopf(art):
    ringe, n = profil(), RILLEN * 16
    w = np.linspace(0, 2 * math.pi, n, endpoint=False)
    welle = (0.5 + 0.5 * np.cos(w * RILLEN)) ** 1.6       # breite Stege, schmale Rillen
    punkte, flaechen, stoffe = [], [], []
    for r, z, k, _ in ringe:
        rr = np.maximum(r - k * welle, 0.0005)
        punkte += list(zip(rr * np.cos(w), rr * np.sin(w), np.full(n, z)))
    for i in range(len(ringe) - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            flaechen.append((a, b, b + n, a + n))
            stoffe.append(ringe[i][3])
    netz = bpy.data.meshes.new("knopf")
    netz.from_pydata(punkte, [], flaechen)
    farbe, koerper, fase, deckel = STOFFE[art]
    for s in (stoff("koerper", farbe, koerper), stoff("fase", farbe, fase), stoff("deckel", farbe, deckel, 0.85)):
        netz.materials.append(s)
    netz.polygons.foreach_set("material_index", stoffe)
    netz.polygons.foreach_set("use_smooth", [True] * len(flaechen))
    netz.update()
    o = bpy.data.objects.new("knopf", netz)
    bpy.context.collection.objects.link(o)
    return o


def licht(ort, gross, kraft, farbe=(1, 1, 1)):
    l = bpy.data.lights.new("licht", "AREA")
    l.shape, l.size, l.energy, l.color = "DISK", gross, kraft, farbe
    o = bpy.data.objects.new("licht", l)
    bpy.context.collection.objects.link(o)
    o.location = ort
    o.rotation_euler = (-Vector(ort)).to_track_quat("-Z", "Y").to_euler()


def buehne(art, breite):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    k = knopf(art)
    bpy.ops.mesh.primitive_plane_add(size=20)
    bpy.context.object.is_shadow_catcher = True
    hell = 1.0 if art == "tinte" else 0.36
    licht((-2.2, 3.4, 4.2), 2.2, 330 * hell)              # Hauptlicht oben links, wirft den Schatten nach unten rechts
    licht((3.6, 1.2, 2.6), 1.2, 70 * hell)
    licht((0.6, -4.0, 2.4), 1.6, 60 * hell)
    welt = bpy.data.worlds.new("welt")
    welt.use_nodes = True
    welt.node_tree.nodes["Background"].inputs[0].default_value = (*([0.30] * 3 if art == "tinte" else [0.42] * 3), 1)
    s = bpy.context.scene
    s.world = welt
    c = bpy.data.cameras.new("kamera")
    c.type, c.ortho_scale = "ORTHO", breite
    o = bpy.data.objects.new("kamera", c)
    bpy.context.collection.objects.link(o)
    o.location = (0, 0, 12)
    s.camera = o
    return k


def rendern(ziel, kante, proben):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples, s.cycles.use_denoising = proben, True
    p = bpy.context.preferences.addons["cycles"].preferences
    p.compute_device_type = "METAL"
    p.get_devices()
    for d in p.devices:
        d.use = d.type == "METAL"
    s.cycles.device = "GPU"
    s.render.use_persistent_data = True         # die Szene bleibt geladen, nur der Knopf dreht
    s.render.resolution_x = s.render.resolution_y = kante
    s.render.film_transparent = True
    s.render.image_settings.file_format, s.render.image_settings.color_mode = "PNG", "RGBA"
    s.view_settings.view_transform, s.view_settings.look = "Standard", "None"
    s.render.filepath = ziel
    bpy.ops.render.render(write_still=True)


def laden(datei):
    b = bpy.data.images.load(datei, check_existing=False)
    p = np.empty(b.size[0] * b.size[1] * 4, np.float32)
    b.pixels.foreach_get(p)
    return p.reshape(b.size[1], b.size[0], 4)


def schatten(p):
    """Schatten leiser und vor dem Bildrand auf null, sonst sieht man die Kante des Bildes."""
    n = p.shape[0]
    y, x = np.mgrid[0:n, 0:n] + 0.5
    r = np.hypot(x - n / 2, y - n / 2) * PUNKT / n
    aus = np.clip((PUNKT / 2 - 1 - r) / (PUNKT / 2 - 1 - RADIUS - 0.6), 0, 1)
    p[..., 3] *= np.where(r > RADIUS + 0.6, 0.7 * aus * aus * (3 - 2 * aus), 1)
    return p


def speichern(p, datei):
    b = bpy.data.images.new("streifen", p.shape[1], p.shape[0], alpha=True)
    b.alpha_mode = "STRAIGHT"
    b.pixels.foreach_set(p.astype(np.float32).ravel())
    b.filepath_raw, b.file_format = datei, "PNG"
    b.save()


def streifen(art):
    """Alle Stellungen über eine Rille nebeneinander. Bild i ist um i/BILDER einer Rille im Uhrzeigersinn gedreht."""
    k = buehne(art, PUNKT / RADIUS)
    with tempfile.TemporaryDirectory() as t:
        teile = []
        for i in range(BILDER):
            k.rotation_euler.z = -2 * math.pi / RILLEN * i / BILDER
            datei = os.path.join(t, f"{i}.png")
            rendern(datei, PUNKT * 2, 256)
            teile.append(schatten(laden(datei)))
    speichern(np.concatenate(teile, axis=1), os.path.join(os.path.dirname(HIER), "Ressourcen", f"knopf-{art}.png"))


def symbol():
    """Ein Knopf in Tinte, gross genug für das App-Symbol. Den Rest setzt Logo/logo.py."""
    buehne("tinte", PUNKT / RADIUS)
    ziel = os.path.join(os.path.dirname(HIER), "Logo", "knopf-gross.png")
    rendern(ziel, 1024, 512)
    speichern(schatten(laden(ziel)), ziel)


if __name__ == "__main__":
    if "symbol" in sys.argv:
        symbol()
    else:
        for art in STOFFE:
            streifen(art)
