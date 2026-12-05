# mbt-film

Record native MoonBit UI into a looping, script-free animated SVG, so a README can show the real app.

- `Film` (native + js): pure. Turns PNG frames into an animated SVG with crossfades, a cursor and click rings.
- `FilmAppKit` (native only): `Camera` drives an `opraying/ui-native` `AppKitSurface`, captures it in memory and builds the reel.

## Example

```moonbit
let cam = @FilmAppKit.Camera::new(panels.card_surface(), title="Sendpoint: note, dictate, paste")

panels.render(empty_card)
panels.flush()
cam.point_at("stack-pill-1")
cam.snap("Empty card", hold=1.4)

panels.render(typed_card)
panels.flush()
cam.point_at("note-editor", click=true)
cam.snap("Typing a note", hold=1.8)

cam.hide_cursor()
cam.snap("Done")
write_file("docs/demo.svg", cam.to_svg())
```

Frames are rendered at `scale` pixels per point (default 2.0), independent of the display, so recordings made on a 1x CI runner are as sharp as on a Retina Mac. Pass `scale=3.0` for extra-crisp frames. A click flag applies to the next `snap` only.

### Smooth motion: `tick` and MP4

`snap` takes a key frame (hold + crossfade). `tick` takes one frame on a fake clock, so it lasts `1/fps` seconds no matter how long rendering took. Step the UI, `flush`, `tick`, repeat:

```moonbit
for i in 0..<132 {
  world = step(world, MeterTick(level(i)))
  panels.render(world)
  panels.flush()
  cam.tick() // 30 fps by default
}
cam.to_mp4("docs/demo.mp4")
```

- SVG: a run of ticks (a burst) is subsampled to at most 8 evenly spaced frames with hard cuts, over the burst's real duration, so the file stays small. Snap-only reels render exactly as before.
- MP4: every tick is kept. Key frames are held for `hold` seconds. Crossfades and the drawn cursor are not rendered (v1: hard cuts, no cursor). Frames are bottom-center padded onto the largest frame's size (rounded up to even), black by default (`bg~`).
- Needs `ffmpeg`: `$FFMPEG`, `/opt/homebrew/bin`, `/usr/local/bin`, then `$PATH`. If it is missing `to_mp4` raises `FilmError::FfmpegNotFound`.

## Use in CI

Copy [`templates/film-preview.yml`](templates/film-preview.yml) to `.github/workflows/`, set your record command, done. Every PR gets one sticky comment with the animated SVG and an MP4 link.

- `.github/actions/setup`: installs MoonBit (cached, version-checked against `moon-version`) and a checksum-pinned static arm64 ffmpeg (cached, exported as `$FFMPEG`). Inputs: `moon-version`, `ffmpeg` (default `true`), `ffmpeg-url`, `ffmpeg-sha256`.
- `.github/actions/preview`: pushes the files to `film-previews` under `pr-<n>/<sha7>/`, upserts the comment, uploads an artifact, and checks every frame is at least 2x sharp (`scripts/check_sharp.mbtx`; `sharp-mode: fail|warn|off`). Inputs: `svg`, `mp4`, `branch`, `comment-title`, `sharp-min`, `sharp-mode`, `github-token`.
- Needs `permissions: contents: write, pull-requests: write`. Fork PRs get a read-only token, so publishing is skipped with a log line.
- MoonBit's installer only serves `latest`, so `moon-version` is enforced, not fetched: a cache miss installs latest and fails if it differs. Bump the input when that happens.

## API

`Film`
- `Reel::new(title~, scale?=2.0)`, `Reel::push(Frame)`, `Reel::snap(name, png, hold?, fade?, cursor?, click?)`, `Reel::to_svg()`
- `Reel::tick(png, fps?=30, cursor?)`: fake-clock frame of `1/fps` s, no fade; consecutive ticks form a burst (`BURST_SVG_FRAMES = 8` kept in the SVG)
- `Reel::video_frames(fps)`: `(frame index, repeat count)` schedule for constant-fps video; `Reel::video_size()`: canvas in pixels, even
- `Frame { name, png, hold, fade, cursor, click, tick }`, `png_size(Bytes)`, `pixel_extent(points, scale)`

`FilmAppKit`
- `Camera::new(surface, title~, scale?=2.0)`: `scale` is pixels per point of every captured frame
- `Camera::point_at(testid, click?=false)`: move the drawn cursor only
- `Camera::click(testid)`, `Camera::type_(testid, text)`: act on the real UI
- `Camera::hide_cursor()`, `Camera::snap(name, hold?=1.5, fade?=0.35)`
- `Camera::tick(fps?=30)`: capture one fake-clock frame
- `Camera::reel()`, `Camera::to_svg()`, `Camera::to_mp4(path, fps?=30, bg?="black")`
- `FilmError`: `NoView`, `CaptureFailed`, `ActionFailed`, `FfmpegNotFound`, `EncodeFailed`

## Building

`opraying/ui-native` and `opraying/objc2` are not on mooncakes, so `moon check` in this repo alone cannot resolve `FilmAppKit`.
Use it from a workspace that provides them (as Sendpoint does via `moon.work` and `vendor/`).
`Film` has no such dependencies; to test it standalone, remove the `import` block from `moon.mod`
and run `moon test -p saiashirwad/film/Film`.

## License

Apache-2.0
