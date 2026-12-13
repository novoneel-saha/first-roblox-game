"""Generate assets/Weapons/Cash19.model.json: the "Cash 19", a fictional compact 9mm pistol.

Built from simple parts using real-world compact-pistol proportions (in millimetres),
converted to studs at 1 stud = 280 mm. Edit the numbers below and re-run:

    py tools/models/cash19.py

Axes: +X = right side of the gun, +Y = up, -Z = forward (muzzle direction).
Origin: rear of the slide at the bottom of the magazine (y = 0 at the mag floor).
"""

import json
import math
from pathlib import Path

MM_PER_STUD = 280.0
OUTPUT = Path(__file__).resolve().parents[2] / "assets" / "Weapons" / "Cash19.model.json"

# Colours (0-255)
SLIDE = (29, 30, 32)
FRAME = (21, 21, 22)
GRIP_TEXTURE = (25, 25, 26)
DARK = (10, 10, 10)
STEEL = (58, 58, 61)
WHITE = (235, 235, 235)

GRIP_ANGLE = 18.0  # degrees the grip leans back from vertical


def stud(value_mm: float) -> float:
    return round(value_mm / MM_PER_STUD, 5)


def vec(x: float, y: float, z: float) -> list[float]:
    return [stud(x), stud(y), stud(z)]


def color(rgb: tuple[int, int, int]) -> list[float]:
    return [round(c / 255, 4) for c in rgb]


IDENTITY = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]


def rot_x(degrees: float) -> list[list[float]]:
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [[1, 0, 0], [0, round(c, 6), round(-s, 6)], [0, round(s, 6), round(c, 6)]]


def rot_y(degrees: float) -> list[list[float]]:
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [[round(c, 6), 0, round(s, 6)], [0, 1, 0], [round(-s, 6), 0, round(c, 6)]]


def apply(matrix: list[list[float]], v: tuple[float, float, float]) -> tuple[float, float, float]:
    return tuple(sum(matrix[r][c] * v[c] for c in range(3)) for r in range(3))  # type: ignore[return-value]


def part(name, size, pos, rgb, material="SmoothPlastic", rotation=IDENTITY, shape=None, children=None, moves=None):
    props = {
        "Anchored": True,
        "CanCollide": False,
        "CanTouch": False,
        "Size": vec(*size),
        "CFrame": {"CFrame": {"position": vec(*pos), "orientation": rotation}},
        "Color": color(rgb),
        "Material": material,
        "TopSurface": "Smooth",
        "BottomSurface": "Smooth",
    }
    if shape:
        props["Shape"] = shape
    node = {"name": name, "className": "Part", "properties": props}
    if moves:
        # Which moving group the part belongs to ("Slide" or "Magazine"); the game welds the
        # group to its root part so the slide can cycle and the magazine can drop out.
        node["attributes"] = {"Moves": moves}
    if children:
        node["children"] = children
    return node


# Cylinders in Roblox run along the part's X axis; turn them to point along Z.
ALONG_Z = rot_y(90)


def build() -> dict:
    parts = []

    # --- Slide -----------------------------------------------------------------
    slide_len, slide_w, slide_h = 186, 25.5, 28
    slide_y = 113  # centre height (slide spans y 99..127)
    marking = {
        "name": "Marking",
        "className": "SurfaceGui",
        "properties": {
            "Face": "Left",
            "SizingMode": "FixedSize",
            "CanvasSize": [1860, 280],
            "LightInfluence": 1,
        },
        "children": [
            {
                "name": "Name",
                "className": "TextLabel",
                "properties": {
                    "BackgroundTransparency": 1,
                    "Position": {"UDim2": [[0.08, 0], [0.22, 0]]},
                    "Size": {"UDim2": [[0.34, 0], [0.56, 0]]},
                    "Text": "CASH 19",
                    "TextScaled": True,
                    "Font": "GothamBold",
                    "TextColor3": color((150, 150, 152)),
                    "TextXAlignment": "Left",
                },
            }
        ],
    }
    parts.append(part("Slide", (slide_w, slide_h, slide_len), (0, slide_y, -slide_len / 2), SLIDE, "Metal",
                      children=[marking], moves="Slide"))

    # Rear cocking serrations: dark grooves on both sides.
    for i in range(6):
        z = -6 - i * 4.2
        for side, x in (("L", -(slide_w / 2 + 0.25)), ("R", slide_w / 2 + 0.25)):
            parts.append(part(f"Serration{side}{i + 1}", (0.5, 21, 1.6), (x, slide_y, z), DARK, moves="Slide"))

    # Ejection port: barrel hood visible on top, port edge on the right side.
    parts.append(part("BarrelHood", (13, 1.0, 34), (1.5, 127.4, -64), STEEL, "Metal", moves="Slide"))
    parts.append(part("EjectionPortEdge", (0.5, 8, 34), (slide_w / 2 + 0.25, 122, -64), DARK, moves="Slide"))

    # Muzzle: barrel crown, bore, and the recoil spring hole under it.
    parts.append(part("BarrelCrown", (1.2, 14, 14), (0, 115, -186.6), STEEL, "Metal", ALONG_Z, "Cylinder", moves="Slide"))
    parts.append(part("Bore", (1.3, 9, 9), (0, 115, -186.65), DARK, rotation=ALONG_Z, shape="Cylinder", moves="Slide"))
    parts.append(part("RecoilSpringHole", (0.6, 8, 8), (0, 103, -186.3), DARK, rotation=ALONG_Z, shape="Cylinder", moves="Slide"))

    # Sights: front post with a white dot; U-notch rear sight with white outline.
    parts.append(part("FrontSight", (3.4, 5.5, 6), (0, 129.75, -179), DARK, moves="Slide"))
    parts.append(part("FrontSightDot", (1.4, 1.4, 0.4), (0, 130.6, -175.8), WHITE, "Neon", moves="Slide"))
    parts.append(part("RearSightBase", (22, 3, 7), (0, 128.5, -12), DARK, moves="Slide"))
    for side, x in (("L", -7.25), ("R", 7.25)):
        parts.append(part(f"RearSightPost{side}", (7.5, 3.5, 7), (x, 131.75, -12), DARK, moves="Slide"))
        parts.append(part(f"RearSightMark{side}", (3.5, 1.2, 0.4), (x, 131.6, -8.3), WHITE, "Neon", moves="Slide"))

    # --- Frame -----------------------------------------------------------------
    parts.append(part("Frame", (23, 16, 178), (0, 91, -95), FRAME, "SmoothPlastic"))
    parts.append(part("RailSlot", (23.4, 2.5, 4), (0, 84, -150), DARK))
    parts.append(part("TakedownLever", (24.6, 2.5, 6), (0, 97.5, -110), DARK))
    parts.append(part("SlideStop", (1.2, 3.5, 16), (-12.1, 95.5, -80), DARK))
    parts.append(part("MagRelease", (25, 7, 6), (0, 78, -58), DARK))
    parts.append(part("Beavertail", (24, 8, 18), (0, 86, -10), FRAME, "SmoothPlastic"))

    # Trigger guard (squared front, like most polymer pistols).
    parts.append(part("TriggerGuardBottom", (21, 5, 64), (0, 62.5, -82), FRAME, "SmoothPlastic"))
    parts.append(part("TriggerGuardFront", (21, 22, 5), (0, 72.5, -111.5), FRAME, "SmoothPlastic"))

    # Trigger with its safety blade, tilted so the bottom points slightly forward.
    trigger_tilt = rot_x(12)
    parts.append(part("Trigger", (6, 18, 4.5), (0, 75, -79), DARK, rotation=trigger_tilt))
    parts.append(part("TriggerSafety", (2.2, 10, 5.0), (0, 72, -79.4), (42, 42, 44), rotation=trigger_tilt))

    # --- Grip (angled) -----------------------------------------------------------
    grip_rot = rot_x(-GRIP_ANGLE)
    up = apply(grip_rot, (0, 1, 0))  # direction from the bottom of the grip to the top
    top = (0.0, 84.0, -36.0)  # top centre of the grip, where it meets the frame
    grip_len, grip_w, grip_d = 82, 29, 48

    def along_grip(distance_down: float) -> tuple[float, float, float]:
        return tuple(top[i] - up[i] * distance_down for i in range(3))  # type: ignore[return-value]

    parts.append(part("Grip", (grip_w, grip_len, grip_d), along_grip(grip_len / 2), FRAME, "SmoothPlastic", grip_rot))
    # Textured side panels, slightly proud of the grip so the texture shows.
    parts.append(part("GripTexture", (grip_w + 0.6, 52, 38), along_grip(45), GRIP_TEXTURE, "Concrete", grip_rot))
    # Magazine body: hidden inside the grip until it drops out during a reload.
    parts.append(part("Magazine", (grip_w - 4, grip_len - 4, grip_d - 6), along_grip(grip_len / 2 + 2), DARK,
                      "SmoothPlastic", grip_rot, moves="Magazine"))
    parts.append(part("MagazineBase", (30, 7, 51), along_grip(grip_len + 3.5), DARK, "SmoothPlastic", grip_rot, moves="Magazine"))

    return {
        "className": "Model",
        "attributes": {
            "DisplayName": "Cash 19",
            "Caliber": "9x19mm",
            "MagazineSize": 15,
        },
        "children": parts,
    }


def main() -> None:
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(build(), indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"Wrote {OUTPUT}")


if __name__ == "__main__":
    main()
