# xearth for macOS

A Homebrew tap for [xearth](https://xearth.org/) 1.1, Kirk Johnson's 1999 program that draws the Earth as seen from space, lit by the current position of the sun. It includes `xearth-wallpaper`, which sets the image as your macOS wallpaper without an X server.

## Install

```sh
brew install joelbraun/xearth/xearth
```

## Use

Set the wallpaper once:

```sh
xearth-wallpaper
```

Update it every 5 minutes, and start again at login:

```sh
brew services start xearth
```

Stop with `brew services stop xearth`. This doesn't bring back your previous wallpaper, so make a note of it first.

## Options

Put xearth options in `~/.xearth-wallpaper`. Quote values that contain spaces, and start comment lines with `#`:

```
# smaller globe with city names, always centred on North America
-mag 0.75
-markers
-pos "fixed 40 -95"
```

Options given on the command line are used instead of the file. `man xearth` lists them all; those that only apply to X11 windows, such as `-label` and `-gamma`, have no effect here.

To mark your own places, add `-markerfile` with a full path (`~` is not expanded). The file has one place per line:

```
42.33 -71.08 "Boston, MA"
48.1  11.6   "München"  align=left
```

## Changes from xearth 1.1

- `-markers` and `-markerfile` also work with `-ppm` output, drawn with CoreText. They are off by default there.
- Built without imake.

## Known limits

- All displays get the same image, rendered at the main display's size.
- macOS may only change the wallpaper of the current Space, and old images are deleted. Other Spaces may lose their image until the next update there.

## License

xearth may be used, copied, modified and distributed for non-commercial and not-for-profit purposes only. See [LICENSE](LICENSE).
