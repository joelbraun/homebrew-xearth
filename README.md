# xearth for macOS

A Homebrew tap for [xearth](https://xearth.org/), Kirk Johnson's [1993 program](HISTORY) that draws the Earth as seen from space, lit by the current position of the sun. It includes `xearth-wallpaper`, which sets the image as your macOS wallpaper without an X server and keeps it up to date as the position of the earth changes.

![A Mac desktop with xearth as the wallpaper: a shaded globe with a grid, city names, stars and a label](images/screenshot.png)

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

For the look in the screenshot, create `~/.xearth-wallpaper` first:

```sh
cat > ~/.xearth-wallpaper <<'EOF'
-mag 0.82
-pos "sunrel 15 50"
-rot galactic
-night 22
-term 25
-grid
-markers
-starfreq 0.006
-bigstars 60
-label
EOF
```

Stop with `brew services stop xearth`. This doesn't bring back your previous wallpaper. 

## Options

Put xearth options in `~/.xearth-wallpaper`. Quote values that contain spaces, and start comment lines with `#`:

```
# smaller globe with city names, always centred on North America
-mag 0.75
-markers
-pos "fixed 40 -95"
```

Options given on the command line are used instead of the file. `man xearth` lists them all; those that only apply to X11 windows, such as `-gamma`, have no effect here.

`-label` shows the time, viewing position and sun position in the lower right corner. To move it, add `-labelpos` with pixel offsets from the edges: `+40+100` is the upper left, `-40-40` the lower right.

To mark your own places, add `-markerfile` with a full path (`~` is not expanded). The file has one place per line:

```
42.33 -71.08 "Boston, MA"
48.1  11.6   "München"  align=left
```

## Changes from xearth 1.1

- `-markers`, `-markerfile`, `-label` and `-labelpos` also work with `-ppm` output, drawn with CoreText. They are off by default there.
- Built without imake.

## Known limits

- All displays get the same image, rendered at the main display's size.
- macOS only changes the wallpaper of the current Space. Other Spaces keep what they had until an update runs while you are there.
- Two files (`earth-a.png` and `earth-b.png`) are alternated in `~/Library/Application Support/xearth` so macOS reloads the wallpaper on each update without accumulating entries in System Settings.

## License

xearth may be used, copied, modified and distributed for non-commercial and not-for-profit purposes only. See [LICENSE](LICENSE).
