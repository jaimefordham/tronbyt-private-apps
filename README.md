# Floppy for Tronbyt

A pixel art animation of Floppy, a plush bunny, hopping across the display in
about five seconds.

![Floppy hopping across the display](images/floppy.gif)

## Details

- Supported size: 64x32 (the standard Tronbyt/Tidbyt display).
- Animation: 40 frames at 125 ms, about 5 seconds per loop.
- Settings: none.
- Data: none. The app makes no network requests.

## Install

1. Push this repository to GitHub.
2. In your Tronbyt server, go to **Settings -> Content and Firmware -> Custom Apps Repository**.
3. Enter this repository's clone URL and save/refresh.
4. Find **Floppy** in Add App and install it.

Names and locations can vary by server version.

## Develop

```sh
pixlet serve apps/floppy/floppy.star --no-browser
pixlet lint apps/floppy/floppy.star
pixlet check apps/floppy/floppy.star
```

Floppy is drawn from ellipses in `apps/floppy/floppy.star`, so the sprite
can be tweaked there (for example `EAR_TILT_DEGREES`).

Regenerate the catalog previews with:

```sh
pixlet render apps/floppy/floppy.star -o apps/floppy/floppy.webp
pixlet render apps/floppy/floppy.star --2x -o apps/floppy/floppy@2x.webp
```
