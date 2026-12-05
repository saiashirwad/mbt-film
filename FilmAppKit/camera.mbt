///|
/// Failures while driving or capturing the UI.
pub suberror FilmError {
  NoView(String)
  CaptureFailed(String)
  ActionFailed(String)
}

///|
pub impl Show for FilmError with fn output(self, logger) {
  match self {
    NoView(id) => logger.write_string("no view with testid \{id}")
    CaptureFailed(name) => logger.write_string("capture failed for \{name}")
    ActionFailed(what) => logger.write_string("action failed: \{what}")
  }
}

///|
/// Records an `AppKitSurface` into a `@Film.Reel`. The drawn cursor is
/// separate from the real UI: it only moves when you tell it to.
pub struct Camera {
  priv surface : @UiAppKit.AppKitSurface
  priv reel : @Film.Reel
  priv mut cursor : (Double, Double)?
  priv mut pending_click : Bool
}

///|
/// The reel scale is read from the surface's window backing scale.
pub fn Camera::new(
  surface : @UiAppKit.AppKitSurface,
  title~ : String,
) -> Camera {
  let scale = surface.window().backing_scale_factor()
  {
    surface,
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
  let png = capture_png(self.surface)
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
  })
  self.pending_click = false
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
fn capture_png(surface : @UiAppKit.AppKitSurface) -> Bytes {
  guard surface.window().content_view() is Some(content) else { return b"" }
  content.layout_subtree_if_needed()
  let bounds = content.bounds()
  if bounds.size.width <= 0.0 || bounds.size.height <= 0.0 {
    return b""
  }
  guard content.bitmap_image_rep_for_caching_display_in_rect(bounds)
    is Some(rep) else {
    return b""
  }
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
