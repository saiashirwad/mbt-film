# mbt-film

Record native MoonBit UI offscreen into animated **WebP**, **MP4**, and optional **SVG**, so READMEs and PR comments can show the real app at 2x Retina sharpness.

- `Film` (native + js): pure reel model, frame schedule, and optional SVG export.
- `FilmAppKit` (native macOS): `Camera` drives an `opraying/ui-native` `AppKitSurface`, renders crisp 2x frames with a pointer cursor and click rings, and writes `.webp` (`img2webp`), `.mp4` (`ffmpeg`), and/or `.svg`.

## Example

```moonbit
let options = @FilmAppKit.Options::from_env()
let cam = @FilmAppKit.Camera::new(surface, title="App demo", options~)

cam.point_at("stack-pill-1")
cam.snap("Empty card", hold=1.4, fade=0.0)

cam.point_xy(120.0, 140.0, click=true)
cam.burst(0.5, 30.0, i => step(i), () => render())

cam.hide_cursor()
ignore(cam.write("docs/demo")) // writes docs/demo.webp and docs/demo.mp4 by default
```

## Configuration (`Options::from_env`)

- `FILM_FORMATS`: comma list of `webp`, `mp4`, `svg` (default: `webp,mp4`)
- `FILM_FPS`: video/WebP frame rate `1..240` (default: `30`)
- `FILM_SCALE`: pixels per point `0.5..8` (default: `2`)
- `FILM_WEBP_QUALITY`: WebP quality `0..100` (default: `85`)
- `FILM_MP4_CRF`: x264 quality `0..51` (default: `20`)
- `FILM_MP4_BG`: canvas padding color for variable-height frames (default: `black`)
- `FILM_SVG_BURST`: max burst frames kept in SVG (default: `8`)

## API (`FilmAppKit`)

- `Camera::new(surface, title~, options?)`
- `Camera::from_renderer(size~, draw, title~, options?)`: record any renderer (e.g. a Core Animation layer tree) instead of an `AppKitSurface`. `draw(rep)` paints each frame into an `NSBitmapImageRep` of `size * scale` pixels; use `point_xy` for the cursor.
- `Camera::point_at(testid, click?=false)`, `Camera::point_xy(x, y, click?=false)`, `Camera::hide_cursor()`
- `Camera::click(testid)`, `Camera::type_(testid, text)`
- `Camera::snap(name, hold?=1.5, fade?=0.35)`, `Camera::tick(fps?)`, `Camera::burst(seconds, step_hz, step, render)`
- `Camera::write(base)`, `Camera::to_webp(path)`, `Camera::to_mp4(path)`, `Camera::to_svg()`

## GitHub Actions

- `saiashirwad/mbt-film/.github/actions/setup@<sha>`: installs pinned MoonBit, `ffmpeg`, and `img2webp` (`webp`).
- `saiashirwad/mbt-film/.github/actions/preview@<sha>`: publishes `webp`/`mp4`/`svg` to the `film-previews` branch under `name` and updates a sticky PR comment.

## License

Apache-2.0
