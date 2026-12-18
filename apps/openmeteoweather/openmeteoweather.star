"""
Open-Meteo Weather
Choose animated hourly or three-day weather with fixed high and low temperatures.

Weather: Open-Meteo forecast API (free, no key)
Smoke: Open-Meteo air-quality API, PM2.5 (free, no key)

Based on https://github.com/tronbyt/apps/tree/main/apps/weatherdiorama3day.
and https://github.com/tronbyt/apps/tree/main/apps/weatherdioramahourly.
Modified to combine both forecasts on a black background with a centered banner.
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("math.star", "math")
load("render.star", "render")
load("schema.star", "schema")
load("time.star", "time")

FRAMES = 48  # 120 ms each; every scene loop below has a period that divides 16
COLS = [(0, 22), (22, 22), (44, 20)]
WARM = "#FFD9B0"  # warm white: softer than pure white on LEDs
PALE_LOW = "#9FD4FF"
LABEL = "#E0C890"
HEX = "0123456789ABCDEF"

# ── color helpers ────────────────────────────────────────────────────────────
def h2(n):
    n = max(0, min(255, int(n)))
    return HEX[n // 16] + HEX[n % 16]

def rgb(c):
    return [int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16)]

def mix(a, b, f):
    x = rgb(a)
    y = rgb(b)
    return "#" + "".join([h2(x[i] + (y[i] - x[i]) * f) for i in range(3)])

def sky():
    return render.Box(width = 64, height = 32, color = "#000000")

# ── pixel art ────────────────────────────────────────────────────────────────
CLOUD = [
    "......WWWW.........",
    "....WWWWWWW..WWW...",
    "..WWWWWWWWWWWWWWWW.",
    ".WWWWWWWWWWWWWWWWWW",
    "WWWWWWWWWWWWWWWWWWW",
    ".GGGGGGGGGGGGGGGGG.",
]
SMALL_CLOUD = [
    "....WWWW......",
    "..WWWWWWW.WW..",
    ".WWWWWWWWWWWWW",
    "WWWWWWWWWWWWWW",
    ".GGGGGGGGGGGG.",
]
BOLT = [
    "..YY",
    ".YY.",
    "YYYY",
    "..YY",
    ".YY.",
    ".Y..",
    "Y...",
]

# light cloud (partly/cloudy) and heavy cloud (precip) per time of day
LIGHT_CLOUD = {
    "dawn": {"W": "#F0CFC0", "G": "#A08090"},
    "day": {"W": "#E8EEF2", "G": "#8A97A6"},
    "dusk": {"W": "#D8A0A8", "G": "#705068"},
    "night": {"W": "#4A5468", "G": "#2A3242"},
}
HEAVY_CLOUD = {
    "dawn": {"W": "#A89098", "G": "#6A5A68"},
    "day": {"W": "#9AA4B0", "G": "#5A6470"},
    "dusk": {"W": "#806878", "G": "#4A3A50"},
    "night": {"W": "#3A4252", "G": "#22283A"},
}
FOG = {"dawn": "#B8A0A0", "day": "#A8B2BC", "dusk": "#8A6A7A", "night": "#2E3440"}
RAIN = {"dawn": "#7AB8F0", "day": "#6AB8FF", "dusk": "#7AA0E0", "night": "#4A80C0"}

def pixart(rows, pal):
    out = []
    for r in rows:
        cells = []
        prev = None
        n = 0
        for i in range(len(r) + 1):
            ch = r[i] if i < len(r) else None
            if ch == prev:
                n += 1
                continue
            if prev != None:
                if prev == ".":
                    cells.append(render.Box(width = n, height = 1))
                else:
                    cells.append(render.Box(width = n, height = 1, color = pal[prev]))
            prev = ch
            n = 1
        out.append(render.Row(children = cells))
    return render.Column(children = out)

def moon_rows(phase):
    # lit side follows the Northern Hemisphere view: waxing lights the right
    p = phase / 8.0
    c = math.cos(2 * math.pi * p)
    rows = []
    for y in range(9):
        dy = y - 4
        hw = math.sqrt(max(0.0, 20.25 - dy * dy))
        row = ""
        for x in range(9):
            dx = x - 4
            if dx * dx + dy * dy > 20:
                row += "."
            elif (p <= 0.5 and dx > c * hw) or (p > 0.5 and dx < -c * hw):
                row += "L"
            else:
                row += "D"
        rows.append(row)
    return rows

MOON_PAL = {"L": "#F2EBD0", "D": "#1C2438"}

def at(x, y, child):
    return render.Padding(pad = (x, y, 0, 0), child = child)

def txt(s, color, font = "tom-thumb"):
    return render.Text(str(s), font = font, color = color)

# ── scene pieces ─────────────────────────────────────────────────────────────
STARS = [(1, 2), (19, 1), (17, 7), (3, 9), (20, 11), (8, 0), (13, 10), (2, 15)]

def stars(x0, w, f, count):
    out = []
    for k in range(count):
        sx, sy = STARS[k]
        if sx >= w:
            continue
        bright = (f + k * 3) % 8 < 5
        out.append(at(x0 + sx, sy, render.Box(width = 1, height = 1, color = "#C8D0E8" if bright else "#4A5470")))
    return out

def sky_pos(x0, w, tod):
    # one fixed spot per time of day for the 9px sun/moon, whatever the condition:
    # dawn low on the left, day high in the middle, dusk low on the right, night moon in the middle
    if tod == "dawn":
        return (x0 + 2, 2)
    if tod == "dusk":
        return (x0 + w - 11, 2)
    if tod == "night":
        return (x0 + w // 2 - 4, 1)
    return (x0 + w // 2 - 4, 0)

def sun(x0, w, tod, f, smoke = False):
    x, y = sky_pos(x0, w, tod)
    if smoke:
        # a dim red disk with no glow, the way the sun looks through wildfire smoke
        return [at(x + 1, y + 1, render.Circle(diameter = 7, color = "#C8402A"))]
    if tod == "day":
        ring, core = "#7A6420", "#FFC830"
    elif tod == "dawn":
        ring, core = "#7A3A20", "#FF9A3C"
    else:
        ring, core = "#6A2A30", "#FF7040"
    glow = "#FFF0A0" if f % 8 < 4 else "#FFE070"
    return [
        at(x, y, render.Circle(diameter = 9, color = ring)),
        at(x + 1, y + 1, render.Circle(diameter = 7, color = core)),
        at(x + 3, y + 3, render.Circle(diameter = 3, color = glow if tod == "day" else core)),
    ]

def sun_or_moon(x0, w, tod, f, ph, smoke, star_count):
    if tod == "night":
        x, y = sky_pos(x0, w, tod)
        return stars(x0, w, f, star_count) + [moon(x, y, ph, smoke)]
    return sun(x0, w, tod, f, smoke)

def moon(x, y, phase, smoke = False):
    return at(x, y, pixart(moon_rows(phase), {"L": "#F0A060", "D": "#2A1810"} if smoke else MOON_PAL))

def drift(f, wind = False):
    if wind:
        return [0, 1, 2, 3, 3, 2, 1, 0][(f // 2) % 8]
    d = (f // 4) % 4
    return d if d < 3 else 1

def falling(x0, w, f, n, top, span, speed, color, h = 1, sway = False, slant = False):
    out = []
    for k in range(n):
        dx = (k * 3 + (k % 2) + k // 7) % (w - 2) + 1
        if sway:
            dx += ((f // 4 + k) % 4) // 2
        dy = top + ((k * 5 + f * speed) % span)
        if slant:
            # wind pushes everything right as it falls
            dx = 1 + (dx - 1 + (dy - top) // 2) % (w - 2)
            if h > 1:
                out.append(at(x0 + dx, dy, render.Box(width = 1, height = 1, color = color)))
                out.append(at(x0 + (dx + 1) % w, dy + 1, render.Box(width = 1, height = 1, color = color)))
                continue
        out.append(at(x0 + dx, dy, render.Box(width = 1, height = h, color = color)))
    return out

COUNTS = {
    "rain": {"light": 4, "mod": 7, "heavy": 12},
    "showers": {"light": 3, "mod": 5, "heavy": 9},
    "snow": {"light": 4, "mod": 8, "heavy": 14},
    "drizzle": {"light": 4, "mod": 4, "heavy": 6},
    "storm": {"light": 9, "mod": 9, "heavy": 12},
}

def wind_streaks(x0, w, tod, f, smoke):
    col = "#C0A080" if smoke else "#5A6478" if tod == "night" else "#C8D4E0"
    out = []
    for k, row in enumerate([3, 10, 23]):
        x = (f * 3 + k * 9) % 24 - 2
        lo = max(0, x)
        hi = min(w, x + 4)
        if hi > lo:
            out.append(at(x0 + lo, row, render.Box(width = hi - lo, height = 1, color = col)))
    return out

def scene(s, x0, w, f):
    c = s["c"]
    tod = s["tod"]
    ph = int(s.get("ph", 4))
    wind = bool(s.get("wind"))
    smoke = bool(s.get("smoke"))
    heavy = s.get("i", "mod") == "heavy"
    n = COUNTS.get(c, {}).get(s.get("i", "mod"), 0)
    d = drift(f, wind)
    els = []
    if c == "clear":
        els += sun_or_moon(x0, w, tod, f, ph, smoke, 3 if smoke else 8)
    elif c == "partly":
        # cloud sits across the lower half of the sun/moon, wherever it is
        els += sun_or_moon(x0, w, tod, f, ph, smoke, 4)
        cy = 4 if tod == "day" else 5
        els.append(at(x0 + 1 + d, cy, pixart(CLOUD, LIGHT_CLOUD[tod])))
    elif c == "showers":
        # on-and-off rain: sun or moon still out, one small cloud raining beside it
        els += sun_or_moon(x0, w, tod, f, ph, smoke, 3)
        cx = x0 + w - 15 if tod == "dawn" else x0 + 1 if tod == "dusk" else x0 + 4
        cy = 4 if tod in ("dawn", "dusk") else 5
        els += falling(cx + 1, 12, f, n, cy + 4, 16, 2, RAIN[tod], h = 2, slant = wind)
        pal = HEAVY_CLOUD[tod]
        if heavy:
            pal = {"W": mix(pal["W"], "#000000", 0.25), "G": mix(pal["G"], "#000000", 0.25)}
        els.append(at(cx + d // 2, cy, pixart(SMALL_CLOUD, pal)))
    elif c == "cloudy":
        back = {"W": LIGHT_CLOUD[tod]["G"], "G": HEAVY_CLOUD[tod]["G"]}
        els.append(at(x0 + 3 - d, 0, pixart(CLOUD, back)))
        els.append(at(x0 + d, 3, pixart(CLOUD, LIGHT_CLOUD[tod])))
    elif c == "fog":
        col = FOG[tod]
        for row in [2, 5, 8, 22, 24]:
            shift = (f // 2 + row * 3) % 8 if row % 2 else (8 - (f // 2) % 8 + row) % 8
            for x in range(x0, x0 + w):
                if (x + shift) % 8 < 6:
                    els.append(at(x, row, render.Box(width = 1, height = 1, color = col)))
    elif c in ("drizzle", "rain", "storm", "snow"):
        pal = HEAVY_CLOUD[tod]
        flash = c == "storm" and f % 16 in (6, 7, 9)
        if heavy and c != "storm":
            pal = {"W": mix(pal["W"], "#000000", 0.25), "G": mix(pal["G"], "#000000", 0.25)}
        if c == "storm":
            pal = {"W": "#C8C8D8", "G": "#8A8AA0"} if flash else {"W": mix(pal["W"], "#000000", 0.25), "G": mix(pal["G"], "#000000", 0.25)}
        if c == "snow":
            els += falling(x0, w, f, n, 7, 16, 1, "#FFFFFF", sway = not wind, slant = wind)
        elif c == "drizzle":
            els += falling(x0, w, f, n, 7, 16, 1, RAIN[tod], slant = wind)
        else:
            els += falling(x0, w, f, n, 7, 16, 2, RAIN[tod], h = 2, slant = wind)
        els.append(at(x0 + 1 + d // 2, 0, pixart(CLOUD, pal)))
        if flash:
            els.append(at(x0 + w - 7, 5, pixart(BOLT, {"Y": "#FFF4A0"})))
    if wind:
        els += wind_streaks(x0, w, tod, f, smoke)
    return els

# ── live data: Open-Meteo forecast + air quality (free, no key) ──────────────
DEFAULT_LAT = "34.2478"  # Ventura, CA
DEFAULT_LON = "-119.2620"

# Pixlet can't catch a request that times out (the whole app errors and Tronbyt skips
# it that round), so keep responses cached long enough to make that rare.
CACHE_TTL = 900  # forecast: 15 min
AQ_CACHE_TTL = 3600  # air quality changes slowly: 1 h

WIND_MPH = 20  # sustained wind that turns on the windy look
GUST_MPH = 30  # ...or gusts at/above this
SMOKE_PM25 = 35.5  # µg/m³; US AQI "unhealthy for sensitive groups" starts here

# WMO weather code -> (condition, intensity). Freezing drizzle/rain draw as plain
# drizzle/rain; snow grains and snow showers draw as snow.
WMO = {
    0: ("clear", "mod"),
    1: ("clear", "mod"),
    2: ("partly", "mod"),
    3: ("cloudy", "mod"),
    45: ("fog", "mod"),
    48: ("fog", "mod"),
    51: ("drizzle", "light"),
    53: ("drizzle", "mod"),
    55: ("drizzle", "heavy"),
    56: ("drizzle", "light"),
    57: ("drizzle", "heavy"),
    61: ("rain", "light"),
    63: ("rain", "mod"),
    65: ("rain", "heavy"),
    66: ("rain", "light"),
    67: ("rain", "heavy"),
    71: ("snow", "light"),
    73: ("snow", "mod"),
    75: ("snow", "heavy"),
    77: ("snow", "light"),
    80: ("showers", "light"),
    81: ("showers", "mod"),
    82: ("showers", "heavy"),
    85: ("snow", "light"),
    86: ("snow", "heavy"),
    95: ("storm", "mod"),
    96: ("storm", "heavy"),
    99: ("storm", "heavy"),
}

SYNODIC_DAYS = 29.530588853
NEW_MOON_UNIX = 947182440  # 2000-01-06 18:14 UTC, a known new moon

def location(config):
    raw = config.get("location")
    if raw:
        loc = json.decode(raw)
        return loc["lat"], loc["lng"]
    return DEFAULT_LAT, DEFAULT_LON

def fetch_json(url, ttl = CACHE_TTL):
    resp = http.get(url, ttl_seconds = ttl)
    if resp.status_code != 200:
        return None
    return resp.json()

def fetch_pm25(lat, lon):
    # hourly PM2.5 keyed by local "YYYY-MM-DDTHH:00"; empty if the air-quality API is down
    data = fetch_json(
        "https://air-quality-api.open-meteo.com/v1/air-quality" +
        "?latitude=" + lat + "&longitude=" + lon +
        "&hourly=pm2_5&timezone=auto&forecast_days=3",
        AQ_CACHE_TTL,
    )
    if data == None or "hourly" not in data:
        return {}
    h = data["hourly"]
    return {t: v for t, v in zip(h["time"], h["pm2_5"]) if v != None}

def local_secs(s):
    # Open-Meteo local time "YYYY-MM-DDTHH:MM" -> seconds on a local (not UTC) clock
    return time.parse_time(s, format = "2006-01-02T15:04").unix

def iround(x):
    return int(math.floor(x + 0.5))

def condition(code):
    return WMO.get(int(code), ("cloudy", "mod"))

def is_windy(speed, gust):
    return (speed or 0) >= WIND_MPH or (gust or 0) >= GUST_MPH

def moon_phase(utc_secs):
    # 0 new … 4 full … 7 waning crescent
    age = ((utc_secs - NEW_MOON_UNIX) / 86400.0) % SYNODIC_DAYS
    return int(math.floor(age / SYNODIC_DAYS * 8 + 0.5)) % 8

def time_of_day(t, rise, sset):
    # dawn/dusk are the ~1.75 h windows around sunrise and sunset
    if rise - 2700 <= t and t < rise + 3600:
        return "dawn"
    if sset - 3600 <= t and t < sset + 2700:
        return "dusk"
    if rise + 3600 <= t and t < sset - 3600:
        return "day"
    return "night"

def render_unavailable():
    # "Weather unavailable" screen: drifting fog and words on black.
    bg = sky()
    words = []
    for dx, dy, color in [(1, 1, "#1A2028"), (0, 0, WARM)]:  # shadow, then text
        words.append(at(dx, dy, render.Box(width = 64, height = 13, child = txt("WEATHER", color, "6x13"))))
        words.append(at(dx, 13 + dy, render.Box(width = 64, height = 8, child = txt("UNAVAILABLE", color, "5x8"))))
    frames = []
    for f in range(FRAMES):
        layers = [bg]

        # fog drifts along the top edge and above the ground, clear of the words
        for row in [0, 23, 24]:
            shift = (f // 2 + row * 3) % 8 if row % 2 else (8 - (f // 2) % 8 + row) % 8
            for x in range(64):
                if (x + shift) % 8 < 6:
                    layers.append(at(x, row, render.Box(width = 1, height = 1, color = FOG["day"])))
        frames.append(render.Stack(children = layers + words))
    return render.Root(delay = 120, child = render.Box(width = 64, height = 32, color = "#000000", child = render.Animation(children = frames)))

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "forecast",
                name = "Forecast",
                desc = "Choose hourly or three-day weather",
                icon = "cloudSun",
                default = "hourly",
                options = [
                    schema.Option(display = "Hourly", value = "hourly"),
                    schema.Option(display = "3 day", value = "daily"),
                ],
            ),
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Where to show the weather for (defaults to Ventura, CA)",
                icon = "locationDot",
            ),
            schema.Dropdown(
                id = "units",
                name = "Units",
                desc = "Temperature units",
                icon = "temperatureHalf",
                default = "F",
                options = [
                    schema.Option(display = "Fahrenheit", value = "F"),
                    schema.Option(display = "Celsius", value = "C"),
                ],
            ),
        ],
    )

def draw(slots, mode):
    bg = sky()
    stacked = []
    if mode == "hourly":
        for i, s in enumerate(slots):
            width = txt(s["hi"], WARM).size()[0] + txt("/", LABEL).size()[0] + txt(s["lo"], PALE_LOW).size()[0]
            stacked.append(width > COLS[i][1])
    frames = []
    for f in range(FRAMES):
        layers = [bg]
        for i, s in enumerate(slots):
            layers += [at(0, 6, item) for item in scene(s, COLS[i][0], COLS[i][1], f)]
            if s["c"] in ("drizzle", "rain", "showers", "storm", "snow"):
                color = "#FFFFFF" if s["c"] == "snow" else RAIN[s["tod"]]
                layers += falling(COLS[i][0], COLS[i][1], f, 4, 10, 2, 1, color)

        # Keep the weather artwork within the six-pixel strip above the temperatures.
        layers.append(at(0, 12, render.Box(width = 64, height = 20, color = "#000000")))
        if mode == "hourly":
            for i, (x0, w) in enumerate(COLS):
                top = 10 if stacked[i] else 11
                layers.append(at(x0, top, render.Box(width = w, height = 12 - top, color = "#000000")))
        banner = render.Row(children = [
            pixart([".YY..", "YYYY.", ".YYWW", "..WWW", "..WWW"], {"Y": "#FFC830", "W": "#A8D8F8"}),
            render.Box(width = 3, height = 5),
            txt("Open-Meteo", "#E8EEF2"),
        ])
        layers.append(at(0, 0, render.Box(width = 64, height = 6, child = banner)))
        for i, s in enumerate(slots):
            x0, w = COLS[i]
            if mode == "daily":
                layers.append(at(x0, 14, render.Box(width = w, height = 6, child = txt(s["t"], WARM))))
                layers.append(at(x0, 20, render.Box(width = w, height = 6, child = txt(s["lo"], PALE_LOW))))
            else:
                high = txt(s["hi"], WARM)
                low = txt(s["lo"], PALE_LOW)
                slash = txt("/", LABEL)
                if not stacked[i]:
                    layers.append(at(x0, 12, render.Box(width = w, height = 6, child = txt(s["t"], "#FFFFFF"))))
                    layers.append(at(x0, 20, render.Box(width = w, height = 6, child = render.Row(children = [high, slash, low]))))
                else:
                    layers.append(at(x0, 11, render.Box(width = w, height = 6, child = txt(s["t"], "#FFFFFF"))))
                    layers.append(at(x0, 16, render.Box(width = w, height = 6, child = high)))
                    layers.append(at(x0, 21, render.Box(width = w, height = 6, child = low)))
            layers.append(at(x0, 26, render.Box(width = w, height = 6, child = txt(s["l"], LABEL))))
        frames.append(render.Stack(children = layers))
    return render.Root(delay = 120, child = render.Box(width = 64, height = 32, color = "#000000", child = render.Animation(children = frames)))

PRECIP_HOURS = 2  # daytime hours of rain/snow/etc. needed before the day shows precipitation
PRECIP = ["drizzle", "showers", "rain", "snow", "storm"]  # least to most severe
SKY = ["clear", "partly", "cloudy", "fog"]  # least to most overcast
LEVELS = ["light", "mod", "heavy"]

def day_condition(codes):
    # Open-Meteo's daily code is the worst of all 24 hours, so a shower at 3 AM would
    # paint the whole day as rain. Instead summarize only the daylight hours: show
    # precipitation if it covers at least PRECIP_HOURS of them, otherwise the most
    # common sky. Ties go to the more severe/overcast condition.
    counts = {}
    levels = {}
    for code in codes:
        c, i = condition(code)
        counts[c] = counts.get(c, 0) + 1
        levels[c] = max(levels.get(c, 0), LEVELS.index(i))
    wet = 0
    for c in PRECIP:
        wet += counts.get(c, 0)
    pool = PRECIP if wet >= PRECIP_HOURS else SKY
    best = None
    for c in pool:
        if counts.get(c, 0) > 0 and (best == None or counts[c] >= counts[best]):
            best = c
    if best == None:
        # only precipitation hours, but too few of them: call it cloudy
        return ("cloudy", "mod")
    return (best, LEVELS[levels[best]])

def main_daily(config):
    lat, lon = location(config)
    unit = "celsius" if config.get("units", "F") == "C" else "fahrenheit"
    wx = fetch_json(
        "https://api.open-meteo.com/v1/forecast" +
        "?latitude=" + lat + "&longitude=" + lon +
        "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset" +
        "&hourly=weather_code,wind_speed_10m,wind_gusts_10m" +
        "&temperature_unit=" + unit + "&wind_speed_unit=mph&timezone=auto&forecast_days=3",
    )
    if wx == None or "daily" not in wx or len(wx["daily"]["time"]) < 3:
        return render_unavailable()
    daily = wx["daily"]
    hourly = wx.get("hourly", {"time": []})
    pm25 = fetch_pm25(lat, lon)

    slots = []
    for i in range(3):
        date = daily["time"][i]
        hi = daily["temperature_2m_max"][i]
        lo = daily["temperature_2m_min"][i]
        code = daily["weather_code"][i]
        if hi == None or lo == None or code == None:
            return render_unavailable()

        # conditions and wind come from the daylight hours only (sunrise to sunset)
        rise = local_secs(daily["sunrise"][i])
        sset = local_secs(daily["sunset"][i])
        codes = []
        windy = False
        for j, ts in enumerate(hourly["time"]):
            if ts[:10] != date:
                continue
            t = local_secs(ts)
            if t < rise or t >= sset or hourly["weather_code"][j] == None:
                continue
            codes.append(hourly["weather_code"][j])
            windy = windy or is_windy(hourly["wind_speed_10m"][j], hourly["wind_gusts_10m"][j])
        c, intensity = day_condition(codes) if codes else condition(code)

        # smoky if the daytime (8 AM-7 PM) average PM2.5 is unhealthy
        total = 0.0
        count = 0
        for h in range(8, 20):
            key = date + "T" + ("0" + str(h))[-2:] + ":00"
            if key in pm25:
                total += pm25[key]
                count += 1
        smoky = count > 0 and total / count >= SMOKE_PM25

        slots.append({
            "c": c,
            "i": intensity,
            "tod": "day",
            "wind": windy,
            "smoke": smoky,
            "l": time.parse_time(date, format = "2006-01-02").format("Mon").upper(),
            "t": iround(hi),
            "lo": iround(lo),
        })
    return draw(slots, "daily")

def hour_label(s):
    h = int(s[11:13])
    return str(h % 12 or 12) + ("AM" if h < 12 else "PM")

def main_hourly(config):
    lat, lon = location(config)
    unit = "celsius" if config.get("units", "F") == "C" else "fahrenheit"
    wx = fetch_json(
        "https://api.open-meteo.com/v1/forecast" +
        "?latitude=" + lat + "&longitude=" + lon +
        "&current=temperature_2m,weather_code,wind_speed_10m,wind_gusts_10m" +
        "&hourly=temperature_2m,weather_code,wind_speed_10m,wind_gusts_10m" +
        "&daily=sunrise,sunset,temperature_2m_max,temperature_2m_min" +
        "&temperature_unit=" + unit + "&wind_speed_unit=mph&timezone=auto&forecast_days=3",
    )
    if wx == None or "current" not in wx or "hourly" not in wx:
        return render_unavailable()
    offset = wx.get("utc_offset_seconds", 0)
    pm25 = fetch_pm25(lat, lon)
    sun_times = {
        d: (local_secs(r), local_secs(ss))
        for d, r, ss in zip(wx["daily"]["time"], wx["daily"]["sunrise"], wx["daily"]["sunset"])
    }
    day_range = {
        d: (hi, lo)
        for d, hi, lo in zip(wx["daily"]["time"], wx["daily"]["temperature_2m_max"], wx["daily"]["temperature_2m_min"])
    }

    cur = wx["current"]
    hourly = wx["hourly"]
    hour_key = cur["time"][:13] + ":00"
    if hour_key not in hourly["time"]:
        return render_unavailable()
    base = hourly["time"].index(hour_key) + (1 if int(cur["time"][14:16]) >= 30 else 0)

    picks = [("NOW", cur["time"], cur["temperature_2m"], cur["weather_code"], cur["wind_speed_10m"], cur["wind_gusts_10m"])]
    for step in (3, 6):
        i = base + step
        if i >= len(hourly["time"]):
            return render_unavailable()
        ts = hourly["time"][i]
        picks.append((hour_label(ts), ts, hourly["temperature_2m"][i], hourly["weather_code"][i], hourly["wind_speed_10m"][i], hourly["wind_gusts_10m"][i]))

    slots = []
    for label, ts, temp, code, wind, gust in picks:
        if temp == None or code == None:
            return render_unavailable()
        t = local_secs(ts)
        rise, sset = sun_times.get(ts[:10], (t, t))
        c, intensity = condition(code)
        hi, lo = day_range.get(ts[:10], (None, None))
        slots.append({
            "c": c,
            "i": intensity,
            "tod": time_of_day(t, rise, sset),
            "ph": moon_phase(t - offset),
            "wind": is_windy(wind, gust),
            "smoke": pm25.get(ts[:13] + ":00", 0) >= SMOKE_PM25,
            "l": label,
            "t": iround(temp),
            "hi": iround(hi) if hi != None else "--",
            "lo": iround(lo) if lo != None else "--",
        })
    return draw(slots, "hourly")

def main(config):
    mode = config.get("forecast", "hourly")
    if mode == "hourly":
        return main_hourly(config)
    if mode == "daily":
        return main_daily(config)
    fail("Invalid forecast mode: " + str(mode))
