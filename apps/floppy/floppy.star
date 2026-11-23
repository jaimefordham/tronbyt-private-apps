"""
Applet: Floppy
Summary: Pixel art Floppy hops across
Description: An animated pixel art Floppy the plush bunny hopping across the display.
Author: Jaime Fordham (github.com/jaimefordham)
"""

load("math.star", "math")
load("render.star", "render")
load("schema.star", "schema")

SCREEN_WIDTH = 64
SCREEN_HEIGHT = 32
FRAME_COUNT = 40
FRAME_DELAY_MS = 125  # 40 frames * 125 ms = 5 seconds

HOPS = 4
FRAMES_PER_HOP = FRAME_COUNT // HOPS
HOP_HEIGHT = 7
BLINK_FRAME = 21
EAR_TILT_DEGREES = 18

SPRITE_WIDTH = 24
SPRITE_HEIGHT = 24
GROUND_Y = SCREEN_HEIGHT - 1
SPRITE_TOP_ON_GROUND = GROUND_Y - SPRITE_HEIGHT

COLORS = {
    "W": "#f6f1e9",  # cream fur
    "S": "#d6cab8",  # fur shading
    "P": "#d99aa5",  # pink ears and paws
    "D": "#2a2a4a",  # eyes and nose
}
GROUND_COLOR = "#3b2a1a"
SHADOW_COLOR = "#6b4a2b"

def fill_ellipse(grid, cx, cy, rx, ry, char, shade = False):
    """Paints an ellipse into the sprite grid; shade darkens the right edge."""
    for y in range(SPRITE_HEIGHT):
        for x in range(SPRITE_WIDTH):
            dx = (x + 0.5 - cx) / rx
            dy = (y + 0.5 - cy) / ry
            if dx * dx + dy * dy <= 1.0:
                if shade and dx > 0.55:
                    grid[y][x] = "S"
                else:
                    grid[y][x] = char

def fill_tilted_ellipse(grid, cx, cy, rx, ry, side, char):
    """Paints an ellipse whose lower end leans outward (side -1 left, +1 right)."""
    angle = EAR_TILT_DEGREES * math.pi / 180.0
    sin_a = math.sin(angle)
    cos_a = math.cos(angle)
    for y in range(SPRITE_HEIGHT):
        for x in range(SPRITE_WIDTH):
            dx = x + 0.5 - cx
            dy = y + 0.5 - cy
            across = dx * cos_a - side * dy * sin_a
            along = side * dx * sin_a + dy * cos_a
            if (across / rx) * (across / rx) + (along / ry) * (along / ry) <= 1.0:
                grid[y][x] = char

def draw_ear(grid, cx, cy, side):
    """Draws a broad floppy ear: cream outside, pink inside, leaning outward."""
    fill_tilted_ellipse(grid, cx, cy, 3.6, 6.5, side, "W")
    fill_tilted_ellipse(grid, cx - side * 0.3, cy + 0.5, 2.7, 5.5, side, "P")

def draw_floppy(squash, ear_dx, ear_dy, foot_dy, blink):
    """Builds one pose of Floppy as a grid of characters."""
    grid = [["."] * SPRITE_WIDTH for _ in range(SPRITE_HEIGHT)]

    # Ears hang behind the head and swing with the hop.
    draw_ear(grid, 4.0 + ear_dx, 9.0 + ear_dy, -1)
    draw_ear(grid, 20.0 - ear_dx, 9.0 + ear_dy, 1)

    # Pear-shaped body, compressed when crouching.
    fill_ellipse(grid, 12, 15.5 + squash / 2, 5.5, 6.5 - squash / 2, "W", True)

    # Feet.
    fill_ellipse(grid, 8.5, 21.5 + foot_dy, 3.0, 2.5, "W")
    fill_ellipse(grid, 15.5, 21.5 + foot_dy, 3.0, 2.5, "W", True)

    # Arms with pink paws.
    fill_ellipse(grid, 6.2, 14 + squash, 1.6, 3.2, "W")
    fill_ellipse(grid, 17.8, 14 + squash, 1.6, 3.2, "W", True)
    fill_ellipse(grid, 6.2, 16.2 + squash, 1.4, 1.0, "P")
    fill_ellipse(grid, 17.8, 16.2 + squash, 1.4, 1.0, "P")

    # Round head.
    fill_ellipse(grid, 12, 6 + squash, 6.0, 5.5, "W", True)

    # Face: two small eyes and a nose.
    face_y = int(5.5 + squash)
    if not blink:
        grid[face_y][9] = "D"
        grid[face_y][15] = "D"
    grid[face_y + 2][12] = "D"
    return grid

def run_widget(char, length):
    if char in COLORS:
        return render.Box(width = length, height = 1, color = COLORS[char])
    return render.Box(width = length, height = 1)

def pixel_row(pixels):
    """Turns a list of sprite pixels into a row of widgets, one per colour run."""
    widgets = []
    run_char = pixels[0]
    run_length = 0
    for char in pixels:
        if char == run_char:
            run_length += 1
        else:
            widgets.append(run_widget(run_char, run_length))
            run_char = char
            run_length = 1
    widgets.append(run_widget(run_char, run_length))
    return render.Row(children = widgets)

def visible_range(x, width):
    """Returns the first and last (exclusive) columns of a span that are on screen."""
    first = max(0, -x)
    last = min(width, SCREEN_WIDTH - x)
    return first, last

def hop_pose(frame_in_hop):
    """Returns (airborne progress 0..1, squash, ear dx, ear dy, foot dy)."""
    f = frame_in_hop
    if f == 0:
        return 0.0, 1.0, 0, 1, 0
    if f == 1:
        return 0.0, 2.0, 0, 2, 0  # crouch before jumping
    if f <= 7:
        t = (f - 1.5) / 6.0
        if t < 0.5:
            return t, 0.0, -1, -3, -1  # rising: ears stream up and back
        return t, 0.0, 0, -1, -1
    if f == 8:
        return 1.0, 2.0, 0, 3, 0  # landing: ears overshoot downward
    return 1.0, 1.0, 0, 1, 0

def build_frame(index):
    hop = index // FRAMES_PER_HOP
    progress, squash, ear_dx, ear_dy, foot_dy = hop_pose(index % FRAMES_PER_HOP)

    hop_distance = (SCREEN_WIDTH + SPRITE_WIDTH) / HOPS
    x = int(-SPRITE_WIDTH + hop_distance * (hop + progress) + 0.5)
    height = int(HOP_HEIGHT * math.sin(math.pi * progress) + 0.5)
    y = SPRITE_TOP_ON_GROUND + 1 - height

    grid = draw_floppy(squash, ear_dx, ear_dy, foot_dy, index == BLINK_FRAME)

    first, last = visible_range(x, SPRITE_WIDTH)
    sprite_rows = []
    if last > first:
        for row in grid:
            sprite_rows.append(pixel_row(row[first:last]))

    # The shadow shrinks as Floppy rises.
    shadow_width = 14 - (6 * height) // HOP_HEIGHT
    shadow_x = x + (SPRITE_WIDTH - shadow_width) // 2
    shadow_first, shadow_last = visible_range(shadow_x, shadow_width)

    children = [
        render.Box(width = SCREEN_WIDTH, height = SCREEN_HEIGHT),
        render.Padding(
            pad = (0, GROUND_Y, 0, 0),
            child = render.Box(width = SCREEN_WIDTH, height = 1, color = GROUND_COLOR),
        ),
    ]
    if shadow_last > shadow_first:
        children.append(render.Padding(
            pad = (max(0, shadow_x), GROUND_Y, 0, 0),
            child = render.Box(
                width = shadow_last - shadow_first,
                height = 1,
                color = SHADOW_COLOR,
            ),
        ))
    if last > first:
        children.append(render.Padding(
            pad = (max(0, x), y, 0, 0),
            child = render.Column(children = sprite_rows),
        ))
    return render.Stack(children = children)

def main():
    frames = [build_frame(i) for i in range(FRAME_COUNT)]
    return render.Root(
        delay = FRAME_DELAY_MS,
        child = render.Animation(children = frames),
    )

def get_schema():
    return schema.Schema(version = "1", fields = [])
