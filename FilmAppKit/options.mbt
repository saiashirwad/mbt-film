///|
/// Recording settings. Build one with `Options::default()`, overlay the
/// environment with `Options::from_env()`, or write a struct literal:
/// `{ ..Options::default(), fps: 60 }`. Pass it to `Camera::new`.
pub(all) struct Options {
  /// Video frame rate; also the length of one `tick` (1/fps s).
  fps : Int32
  /// Pixels per point of every captured frame.
  scale : Double
  /// Most frames of one burst kept in the SVG (video keeps all of them).
  svg_burst_frames : Int32
  /// Write `BASE.svg` in `Camera::write`.
  svg : Bool
  /// Write `BASE.mp4` in `Camera::write` (needs ffmpeg).
  mp4 : Bool
  /// Write `BASE.webp` in `Camera::write` (needs img2webp or ffmpeg libwebp_anim).
  webp : Bool
  /// ffmpeg colour for the canvas padding behind smaller frames.
  mp4_bg : String
  /// x264 constant rate factor: 0 lossless .. 51 worst; lower is sharper.
  mp4_crf : Int32
  /// WebP lossy quality: 0..100 (100 = highest).
  webp_quality : Int32
}

///|
pub fn Options::default() -> Options {
  {
    fps: 30,
    scale: 2.0,
    svg_burst_frames: 8,
    svg: true,
    mp4: true,
    webp: false,
    mp4_bg: "black",
    mp4_crf: 20,
    webp_quality: 85,
  }
}

///|
/// Defaults overlaid with `FILM_FPS`, `FILM_SCALE`, `FILM_SVG_BURST`,
/// `FILM_FORMATS` (`svg,mp4` | `svg` | `mp4`), `FILM_MP4_BG` and
/// `FILM_MP4_CRF`. Unset or empty variables keep the default; an invalid
/// value raises `FilmError::BadOption` naming the variable.
pub fn Options::from_env() -> Options raise FilmError {
  let env = @Foundation.NSProcessInfo::process_info().environment()
  Options::from_lookup(name => env.get_str(name).map(s => s.to_string()))
}

///|
/// Like `from_env`, reading variables through `get` (for tests and tools).
pub fn Options::from_lookup(
  get : (String) -> String?,
) -> Options raise FilmError {
  let o = Options::default()
  let val = fn(name : String) -> String? {
    match get(name) {
      Some(s) => {
        let t = s.trim(chars=" \t\r\n").to_owned()
        if t.is_empty() {
          None
        } else {
          Some(t)
        }
      }
      None => None
    }
  }
  let int_in = fn(
    name : String,
    lo : Int32,
    hi : Int32,
    dflt : Int32,
  ) -> Int32 raise FilmError {
    match val(name) {
      None => dflt
      Some(s) => {
        let n = @string.parse_int(s) catch {
          _ => raise BadOption(name, "\"\{s}\" is not an integer")
        }
        if n < lo || n > hi {
          raise BadOption(name, "\{n} is outside \{lo}..\{hi}")
        }
        n
      }
    }
  }

  let fps = int_in("FILM_FPS", 1, 240, o.fps)
  let burst = int_in("FILM_SVG_BURST", 1, 1000, o.svg_burst_frames)
  let crf = int_in("FILM_MP4_CRF", 0, 51, o.mp4_crf)
  let webp_quality = int_in("FILM_WEBP_QUALITY", 0, 100, o.webp_quality)
  let scale = match val("FILM_SCALE") {
    None => o.scale
    Some(s) => {
      let x = @string.parse_double(s) catch {
        _ => raise BadOption("FILM_SCALE", "\"\{s}\" is not a number")
      }
      if !(x >= 0.5 && x <= 8.0) {
        raise BadOption("FILM_SCALE", "\{s} is outside 0.5..8")
      }
      x
    }
  }
  let (svg, mp4, webp) = match val("FILM_FORMATS") {
    None => (o.svg, o.mp4, o.webp)
    Some(s) => {
      let mut svg = false
      let mut mp4 = false
      let mut webp = false
      for part in s.split(",") {
        match part.trim(chars=" ").to_owned() {
          "svg" => svg = true
          "mp4" => mp4 = true
          "webp" => webp = true
          p =>
            raise BadOption(
              "FILM_FORMATS",
              "unknown format \"\{p}\" (use svg, mp4, webp or a comma list)",
            )
        }
      }
      (svg, mp4, webp)
    }
  }
  let bg = match val("FILM_MP4_BG") {
    None => o.mp4_bg
    Some(s) => {
      // The value is spliced into an ffmpeg filter, so allow colour names,
      // #rrggbb and 0xrrggbb[@alpha] only.
      for c in s {
        let ok = (c >= 'a' && c <= 'z') ||
          (c >= 'A' && c <= 'Z') ||
          (c >= '0' && c <= '9') ||
          c == '#' ||
          c == '@' ||
          c == '.'
        if !ok {
          raise BadOption(
            "FILM_MP4_BG",
            "\"\{s}\" is not a colour (e.g. black, #1e1e1e)",
          )
        }
      }
      s
    }
  }
  {
    fps,
    scale,
    svg_burst_frames: burst,
    svg,
    mp4,
    webp,
    mp4_bg: bg,
    mp4_crf: crf,
    webp_quality,
  }
}
