///|
/// Failures while driving or capturing the UI.
pub suberror FilmError {
  NoView(String)
  CaptureFailed(String)
  ActionFailed(String)
  FfmpegNotFound
  EncodeFailed(String)
}

///|
pub impl Show for FilmError with fn output(self, logger) {
  match self {
    NoView(id) => logger.write_string("no view with testid \{id}")
    CaptureFailed(name) => logger.write_string("capture failed for \{name}")
    ActionFailed(what) => logger.write_string("action failed: \{what}")
    FfmpegNotFound =>
      logger.write_string(
        "ffmpeg not found: install it (brew install ffmpeg) or set FFMPEG=/path/to/ffmpeg",
      )
    EncodeFailed(why) => logger.write_string("mp4 encode failed: \{why}")
  }
}

///|
/// Records an `AppKitSurface` into a `@Film.Reel`. The drawn cursor is
/// separate from the real UI: it only moves when you tell it to.
pub struct Camera {
  priv surface : @UiAppKit.AppKitSurface
  priv scale : Double
  priv reel : @Film.Reel
  priv mut cursor : (Double, Double)?
  priv mut pending_click : Bool
}

///|
/// Frames are rendered at `scale` pixels per point (2.0 = Retina), whatever
/// the display's backing scale is, so a recording made on a 1x machine (such
/// as a CI runner) is as sharp as one made on a Retina Mac.
pub fn Camera::new(
  surface : @UiAppKit.AppKitSurface,
  title~ : String,
  scale~ : Double = 2.0,
) -> Camera {
  {
    surface,
    scale,
    reel: @Film.Reel::new(title~, scale~),
    cursor: None,
    pending_click: false,
  }
}

///|
/// Move the drawn cursor to the centre of `testid`. With `click=true` the
/// next snapshot also shows a click ring. Does not touch the real UI.
pub fn Camera::point_at(
  self : Camera,
  testid : String,
  click~ : Bool = false,
) -> Unit raise {
  match view_center(self.surface, testid) {
    Some(p) => {
      self.cursor = Some(p)
      self.pending_click = click
    }
    None => raise NoView(testid)
  }
}

///|
/// Point at `testid` with a click ring, then really click it.
pub fn Camera::click(self : Camera, testid : String) -> Unit raise {
  self.point_at(testid, click=true)
  if !self.surface.click_testid(testid) {
    raise ActionFailed("click \{testid}")
  }
}

///|
/// Type `text` into the editable view `testid`.
pub fn Camera::type_(
  self : Camera,
  testid : String,
  text : String,
) -> Unit raise {
  if !self.surface.edit_testid(testid, text) {
    raise ActionFailed("type into \{testid}")
  }
}

///|
pub fn Camera::hide_cursor(self : Camera) -> Unit {
  self.cursor = None
  self.pending_click = false
}

///|
/// Capture the window in memory and append it as a frame, using the current
/// cursor. The pending click flag is cleared afterwards.
pub fn Camera::snap(
  self : Camera,
  name : String,
  hold~ : Double = 1.5,
  fade~ : Double = 0.35,
) -> Unit raise {
  let png = capture_png(self.surface, self.scale)
  if png.length() == 0 {
    raise CaptureFailed(name)
  }
  self.reel.push({
    name,
    png,
    hold,
    fade,
    cursor: self.cursor,
    click: self.pending_click,
    tick: false,
  })
  self.pending_click = false
}

///|
/// Capture one frame on a fake clock: it lasts `1/fps` seconds in the
/// output, however long the capture really took. Call it in a loop (step the
/// UI, `flush`, `tick`) to record a smooth burst; ticks use the current cursor.
pub fn Camera::tick(self : Camera, fps~ : Int32 = 30) -> Unit raise {
  let png = capture_png(self.surface, self.scale)
  if png.length() == 0 {
    raise CaptureFailed("tick")
  }
  match self.cursor {
    Some(c) => self.reel.tick(png, fps~, cursor=c)
    None => self.reel.tick(png, fps~)
  }
}

///|
pub fn Camera::reel(self : Camera) -> @Film.Reel {
  self.reel
}

///|
pub fn Camera::to_svg(self : Camera) -> String {
  self.reel.to_svg()
}

///|
/// Encode the reel as H.264 MP4 with ffmpeg (found via `$FFMPEG`, Homebrew
/// paths, then `$PATH`). Key frames are held, ticks play at `fps`, and every
/// frame is bottom-center padded onto a `bg` canvas like the SVG. Crossfades
/// and the drawn cursor are not rendered in video.
pub fn Camera::to_mp4(
  self : Camera,
  path : String,
  fps~ : Int32 = 30,
  bg~ : String = "black",
) -> Unit raise {
  guard find_ffmpeg() is Some(ffmpeg) else { raise FfmpegNotFound }
  let reel = self.reel
  let schedule = reel.video_frames(fps)
  if schedule.is_empty() {
    raise EncodeFailed("reel has no frames")
  }
  let (w, h) = reel.video_size()
  // Frames go to a scratch dir as 000000.png, 000001.png, ... (symlinks to
  // each unique PNG) so ffmpeg reads a plain image sequence: no stdin pipe to
  // deadlock or SIGPIPE.
  let dir = "\{path}.frames"
  let fm = @Foundation.NSFileManager::default_manager()
  if fm.file_exists_at_path(dir) {
    fm.remove_item_at_path(dir) catch {
      _ => raise EncodeFailed("cannot clear \{dir}")
    }
  }
  fm.create_directory_at_path_with_intermediate_directories(dir, true) catch {
    _ => raise EncodeFailed("cannot create \{dir}")
  }
  defer remove_quietly(fm, dir)
  encode(fm, ffmpeg, dir, path, schedule, reel, fps, w, h, bg)
}

///|
fn remove_quietly(fm : @Foundation.NSFileManager, path : String) -> Unit {
  fm.remove_item_at_path(path) catch {
    _ => ()
  }
}

///|
fn encode(
  fm : @Foundation.NSFileManager,
  ffmpeg : String,
  dir : String,
  path : String,
  schedule : Array[(Int32, Int32)],
  reel : @Film.Reel,
  fps : Int32,
  w : Int32,
  h : Int32,
  bg : String,
) -> Unit raise {
  let mut seq = 0
  for entry in schedule {
    let (idx, repeat) = entry
    let src = "\{dir}/src\{idx}.png"
    let data = @Foundation.NSData::from_bytes(reel.frames[idx].png)
    if !data.write_to_file(src) {
      raise EncodeFailed("cannot write \{src}")
    }
    for _ in 0..<repeat {
      let name = "\{dir}/\{pad6(seq)}.png"
      fm.create_symbolic_link_at_path_with_destination_path(
        name,
        "src\{idx}.png",
      ) catch {
        _ => raise EncodeFailed("cannot link \{name}")
      }
      seq += 1
    }
  }
  let filter = "pad=\{w}:\{h}:(\{w}-iw)/2:\{h}-ih:color=\{bg},format=yuv420p"
  let args = [
    "-y",
    "-loglevel",
    "error",
    "-framerate",
    fps.to_string(),
    "-i",
    "\{dir}/%06d.png",
    "-vf",
    filter,
    "-c:v",
    "libx264",
    "-preset",
    "medium",
    "-crf",
    "20",
    "-movflags",
    "+faststart",
    path,
  ]
  let task = @Foundation.NSTask::new()
  task.set_executable_url(Some(@Foundation.NSURL::file_path(ffmpeg)))
  task.set_arguments(
    Some(
      @Foundation.NSArrayOf::from_array(
        args.map(a => @Foundation.NSString::from_view(a)),
      ),
    ),
  )
  task.launch_and_return_error() catch {
    _ => raise EncodeFailed("cannot launch \{ffmpeg}")
  }
  task.wait_until_exit()
  let status = task.termination_status()
  if status != 0 {
    raise EncodeFailed("ffmpeg exited with status \{status}")
  }
}

///|
fn pad6(n : Int32) -> String {
  let s = n.to_string()
  "\{"0".repeat(6 - s.length())}\{s}"
}

///|
/// `$FFMPEG`, then Homebrew's two prefixes, then each `$PATH` entry.
fn find_ffmpeg() -> String? {
  let fm = @Foundation.NSFileManager::default_manager()
  let env = @Foundation.NSProcessInfo::process_info().environment()
  let candidates : Array[String] = []
  if env.get_str("FFMPEG") is Some(p) {
    candidates.push(p.to_string())
  }
  candidates.push("/opt/homebrew/bin/ffmpeg")
  candidates.push("/usr/local/bin/ffmpeg")
  if env.get_str("PATH") is Some(p) {
    for dir in p.to_string().split(":") {
      if dir.length() > 0 {
        candidates.push("\{dir}/ffmpeg")
      }
    }
  }
  candidates.iter().find_first(c => fm.is_executable_file_at_path(c))
}

///|
/// Render the window content into a bitmap of `scale` pixels per point and
/// encode it as PNG. The bitmap is allocated here instead of asking the view
/// for one, because the view would size it by the window's backing scale.
fn capture_png(surface : @UiAppKit.AppKitSurface, scale : Double) -> Bytes {
  guard surface.window().content_view() is Some(content) else { return b"" }
  content.layout_subtree_if_needed()
  let bounds = content.bounds()
  if bounds.size.width <= 0.0 || bounds.size.height <= 0.0 {
    return b""
  }
  guard @AppKit.ns_device_rgb_color_space() is Some(rgb) else { return b"" }
  guard @AppKit.NSBitmapImageRep::new_with_bitmap_data_planes(
      b"", // NULL: AppKit allocates the pixels
      pixels_wide=@Film.pixel_extent(bounds.size.width, scale),
      pixels_high=@Film.pixel_extent(bounds.size.height, scale),
      bits_per_sample=8L,
      samples_per_pixel=4L,
      has_alpha=true,
      is_planar=false,
      color_space_name=rgb,
      bytes_per_row=0L,
      bits_per_pixel=0L,
    )
    is Some(rep) else {
    return b""
  }
  // Size in points: drawing into the rep is scaled by pixels / size.
  rep.as_nsimagerep().set_size(bounds.size)
  sharpen_layers(content, scale)
  content.cache_display_in_rect(bounds, to_bitmap_image_rep=rep)
  match
    rep.representation_using_type(
      @AppKit.NSBitmapImageFileType::png(),
      properties=@Foundation.NSDictionary::new(),
    ) {
    Some(data) => data.to_bytes()
    None => b""
  }
}

///|
/// Layer-backed views keep their contents as bitmaps rasterized at the
/// layer's `contentsScale` (the window's backing scale, 1.0 on a CI runner).
/// Captures composite those bitmaps, so without this they would be upscaled.
/// Raise every layer under `view` to `scale` and redraw it. Only layers whose
/// scale differs are touched, so repeated captures stay cheap. The scale is
/// left raised: the window is only used for recording.
fn sharpen_layers(view : @AppKit.NSView, scale : Double) -> Unit {
  if view.layer() is Some(layer) {
    sharpen_layer(layer, scale)
  }
  for sub in view.subviews().iter() {
    sharpen_layers(sub, scale)
  }
}

///|
fn sharpen_layer(layer : @QuartzCore.CALayer, scale : Double) -> Unit {
  if layer.contents_scale() != scale {
    layer.set_contents_scale(scale)
    layer.set_needs_display()
    layer.display_if_needed()
  }
  if layer.sublayers() is Some(subs) {
    for sub in subs.iter() {
      sharpen_layer(sub, scale)
    }
  }
}

///|
/// Window-content point (top-left origin) at the centre of `testid`'s view.
fn view_center(
  surface : @UiAppKit.AppKitSurface,
  testid : String,
) -> (Double, Double)? {
  guard surface.node_by_testid(testid) is Some(id) else { return None }
  guard surface.view_of(id) is Some(view) else { return None }
  let fr = view.frame()
  let mut x = fr.size.width / 2.0
  let mut y = fr.size.height / 2.0 // top-down within `view`
  if !view.is_flipped() {
    y = fr.size.height - y
  }
  let mut cur = view
  // Walk to the content view (the one whose superview is the window frame).
  while cur.superview() is Some(parent) && parent.superview() is Some(_) {
    let f = cur.frame()
    let top = if parent.is_flipped() {
      f.origin.y
    } else {
      parent.bounds().size.height - f.origin.y - f.size.height
    }
    x += f.origin.x
    y += top
    cur = parent
  }
  Some((x, y))
}
