# Tronbyt private apps

A private collection of custom [Tronbyt](https://tronbyt.com/) apps, installed
through the server's Custom Apps Repository setting.

## Apps

| App | Description | Sizes | Preview |
| --- | --- | --- | --- |
| [Floppy](apps/floppy) | Floppy the plush bunny hops across the display in about five seconds. | 64x32 | ![Floppy](images/floppy.gif) |
| [Open-Meteo Weather](apps/openmeteoweather) | Choose an hourly or three-day animated weather forecast. | 64x32 | Hourly: ![Hourly](images/openmeteoweather.gif) 3-day: ![3-day](images/openmeteoweather-3day.gif) |
| [Open-Meteo Diorama 3 Day](apps/diorama3dayblack) | Three-day animated weather with fixed daily highs and lows. | 64x32 | ![Open-Meteo Diorama 3 Day](images/diorama3dayblack.gif) |
| [Open-Meteo Diorama Hourly](apps/dioramahourlyblack) | Animated weather for now, +3h and +6h, with daily highs and lows. | 64x32 | ![Open-Meteo Diorama Hourly](images/dioramahourlyblack.gif) |

Open-Meteo Weather defaults to hourly forecasts; choose **3 day** in its
Forecast setting for the three-day view. The original dioramas remain available
as separate apps. Its hourly view shows each hour's temperature, while the
three-day view shows daily highs and lows.

All three weather apps use [Open-Meteo](https://open-meteo.com/) forecasts and
air-quality data. Temperatures use the configured units: warm white denotes
the daily high and blue the daily low.
The original hourly diorama also shows the daily high and low for each hour's
calendar date; they stack when they do not fit side by side. `--` means a daily
value is unavailable.
Weather scenes remain animated, but temperatures do not animate.

## Repository layout

```text
tronbyt-private-apps/
├── README.md
├── apps/
│   └── <slug>/
│       ├── <slug>.star
│       ├── manifest.yaml
│       ├── <slug>.webp
│       └── <slug>@2x.webp
└── images/
    └── <slug>.gif
```

Each app lives in its own `apps/<slug>/` directory. Keep the directory name,
`packageName`, `.star` filename stem and preview filenames identical, or the
catalog card may show black. Each app needs a unique `id` in its manifest.

## Installing

1. In your Tronbyt server, go to **Settings -> Content and Firmware -> Custom Apps Repository**.
2. Enter this repository's clone URL and save/refresh.
3. For a private repository, set `GITHUB_TOKEN` on the server so it can read it.
4. Find the app in Add App and install it.

Names and locations can vary by server version. Leave the System Apps
Repository unchanged.

## Developing

Run from the repository root, replacing `<slug>` with the app's directory name:

```sh
pixlet serve apps/<slug>/<slug>.star --no-browser
pixlet lint apps/<slug>/<slug>.star
pixlet check apps/<slug>/<slug>.star
```

Regenerate the catalog previews and README image:

```sh
pixlet render apps/<slug>/<slug>.star -o apps/<slug>/<slug>.webp
pixlet render apps/<slug>/<slug>.star --2x -o apps/<slug>/<slug>@2x.webp
pixlet render apps/<slug>/<slug>.star --format gif --magnify 8 -o images/<slug>.gif
```

## Adding an app

1. Create `apps/<slug>/` with the `.star` file, `manifest.yaml` and previews.
2. Run `pixlet lint` and `pixlet check` on it.
3. Add a row to the Apps table above.

## Floppy

Pixel art Floppy hops four times across the display. The animation is 40
frames at 125 ms (about 5 seconds), with no settings and no network requests.
The sprite is drawn from ellipses in `apps/floppy/floppy.star`; for example,
`EAR_TILT_DEGREES` controls how far the ears splay.
