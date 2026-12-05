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
cam.write("docs/demo") // docs/demo.svg and/or docs/demo.mp4, per options.formats
```

Frames are rendered at `options.scale` pixels per point (default 2.0), independent of the display, so recordings made on a 1x CI runner are as sharp as on a Retina Mac. A click flag applies to the next `snap` only. Settings: see [Settings](#settings).

### Smooth motion: `tick` and MP4

`snap` takes a key frame (hold + crossfade). `tick` takes one frame on a fake clock, so it lasts `1/fps` seconds no matter how long rendering took. Step the UI, `flush`, `tick`, repeat:

```moonbit
// 4.4 s of simulated time: the app's meter updates at 30 Hz, the video runs
// at options.fps. Each due step runs, then one frame is captured.
cam.burst(4.4, 30.0, i => world = step(world, MeterTick(level(i))), () => {
  panels.render(world)
  panels.flush()
})
cam.write("docs/demo")
```

`burst(seconds, step_hz, step, render)` keeps the clip `seconds` long whatever `options.fps` is: at 60 fps the meter still steps 30 times a second, each step shown for two frames. For a hand-rolled loop use `cam.tick()` (one frame of `1/fps` s) and `cam.fps()`.

- SVG: a run of ticks (a burst) is subsampled to at most `svg_burst_frames` (default 8) evenly spaced frames with hard cuts, over the burst's real duration, so the file stays small. Snap-only reels render exactly as before.
- MP4: every tick is kept. Key frames are held for `hold` seconds. Crossfades and the drawn cursor are not rendered (v1: hard cuts, no cursor). Frames are bottom-center padded onto the largest frame's size (rounded up to even), `mp4_bg` (default black).
- Needs `ffmpeg`: `$FFMPEG`, `/opt/homebrew/bin`, `/usr/local/bin`, then `$PATH`. If it is missing `to_mp4` raises `FilmError::FfmpegNotFound`. `cam.write` only looks for ffmpeg when mp4 output is on.

## Settings

`Options` holds every recording setting. `Options::default()` gives the defaults below; `Options::from_env()` overlays the environment variables. Apps opt in explicitly: `Camera::new(surface, title=..., options=Options::from_env())`. Nothing reads the environment unless you call it. Unset or empty variables keep the default; an invalid value raises `FilmError::BadOption` naming the variable (it is never silently ignored).

| Field | Env var | Default | Effect |
| --- | --- | --- | --- |
| `fps` | `FILM_FPS` | `30` (1..240) | Video frame rate and the length of one `tick` (1/fps s). |
| `scale` | `FILM_SCALE` | `2` (0.5..8) | Pixels per point of every frame. 3 gives 3x sharper (and larger) files. |
| `svg_burst_frames` | `FILM_SVG_BURST` | `8` (1..1000) | Most frames of one tick burst kept in the SVG. Video keeps all. |
| `svg`, `mp4` | `FILM_FORMATS` | `svg,mp4` | Which files `cam.write(base)` writes: `svg,mp4`, `svg` or `mp4`. |
| `mp4_bg` | `FILM_MP4_BG` | `black` | Padding colour behind smaller frames (name, `#rrggbb`). |
| `mp4_crf` | `FILM_MP4_CRF` | `20` (0..51) | x264 quality; lower is sharper and bigger. |

In code: `{ ..Options::default(), fps: 60 }`. In CI, set the variables in the workflow's `env:` block (see the template); the preview action's `sharp-min` defaults to `FILM_SCALE` (else 2).

## Use in CI

Copy [`templates/film-preview.yml`](templates/film-preview.yml) to `.github/workflows/`, set your record command, done. Every PR gets one sticky comment with the animated SVG and an MP4 link.

- `.github/actions/setup`: installs MoonBit (cached, version-checked against `moon-version`) and a checksum-pinned static arm64 ffmpeg (cached, exported as `$FFMPEG`). Inputs: `moon-version`, `ffmpeg` (default `true`), `ffmpeg-url`, `ffmpeg-sha256`.
- `.github/actions/preview`: pushes the files to `film-previews` under `pr-<n>/<sha7>/`, upserts the comment, uploads an artifact, and checks every frame is at least 2x sharp (`scripts/check_sharp.mbtx`; `sharp-mode: fail|warn|off`). `svg` and `mp4` are each optional (so `FILM_FORMATS=svg` or `mp4` works). Inputs: `svg`, `mp4`, `branch`, `comment-title`, `sharp-min`, `sharp-mode`, `github-token`.
- Needs `permissions: contents: write, pull-requests: write`. Fork PRs get a read-only token, so publishing is skipped with a log line.
- MoonBit's installer only serves `latest`, so `moon-version` is enforced, not fetched: a cache miss installs latest and fails if it differs. Bump the input when that happens.

## API

`Film`
- `Reel::new(title~, scale?=2.0, burst_frames?=8)`, `Reel::push(Frame)`, `Reel::snap(name, png, hold?, fade?, cursor?, click?)`, `Reel::to_svg()`
- `Reel::tick(png, fps?=30, cursor?)`: fake-clock frame of `1/fps` s, no fade; consecutive ticks form a burst (at most `burst_frames` kept in the SVG)
- `Reel::video_frames(fps)`: `(frame index, repeat count)` schedule for constant-fps video; `Reel::video_size()`: canvas in pixels, even
- `Frame { name, png, hold, fade, cursor, click, tick }`, `png_size(Bytes)`, `pixel_extent(points, scale)`

`FilmAppKit`
- `Options { fps, scale, svg_burst_frames, svg, mp4, mp4_bg, mp4_crf }`, `Options::default()`, `Options::from_env()`, `Options::from_lookup(get)`
- `Camera::new(surface, title~, options?=Options::default())`
- `Camera::point_at(testid, click?=false)`: move the drawn cursor only
- `Camera::click(testid)`, `Camera::type_(testid, text)`: act on the real UI
- `Camera::hide_cursor()`, `Camera::snap(name, hold?=1.5, fade?=0.35)`
- `Camera::tick(fps?=options.fps)`: capture one fake-clock frame; `Camera::fps()`, `Camera::options()`
- `Camera::burst(seconds, step_hz, step, render)`: simulated-time burst (see above)
- `Camera::reel()`, `Camera::to_svg()`, `Camera::to_mp4(path)` (uses `options.fps/mp4_bg/mp4_crf`), `Camera::write(base)` (writes `base.svg`/`base.mp4` per options, returns the paths)
- `FilmError`: `NoView`, `CaptureFailed`, `ActionFailed`, `FfmpegNotFound`, `EncodeFailed`, `BadOption`

## Building

`opraying/ui-native` and `opraying/objc2` are not on mooncakes, so `moon check` in this repo alone cannot resolve `FilmAppKit`.
Use it from a workspace that provides them (as Sendpoint does via `moon.work` and `vendor/`).
`Film` has no such dependencies; to test it standalone, remove the `import` block from `moon.mod`
and run `moon test -p saiashirwad/film/Film`.

## License

Apache-2.0
