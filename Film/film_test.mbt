///|
/// 512x256 px PNG signature + IHDR header (no pixel data needed).
let tiny_png : Bytes = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x02\x00\x00\x00\x01\x00"

///|
let tall_png : Bytes = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x01\x00\x00\x00\x02\x00"

///|
test "png_size reads IHDR big-endian" {
  assert_true(@Film.png_size(tiny_png) is Some((512, 256)))
  assert_true(@Film.png_size(b"not a png at all, sorry!!") is None)
  assert_true(@Film.png_size(b"\x89PNG\r\n") is None)
}

///|
fn two_frames() -> @Film.Reel {
  let r = @Film.Reel::new(title="Demo & <co>")
  r.snap("a", tiny_png, hold=1.0, fade=0.5)
  r.snap("b", tiny_png, hold=2.0, fade=0.5)
  r
}

///|
test "keyframe percentages for two frames" {
  // total = 1 + 0.5 + 2 + 0.5 wrap = 4s
  let svg = two_frames().to_svg()
  inspect(
    svg.contains(
      "@keyframes a0{0%{opacity:1}37.5%{opacity:1}37.501%{opacity:0}87.5%{opacity:0}87.501%{opacity:1}100%{opacity:1}}",
    ),
    content="true",
  )
  inspect(
    svg.contains(
      "@keyframes a1{0%{opacity:0}25%{opacity:0}37.5%{opacity:1}87.5%{opacity:1}100%{opacity:0}}",
    ),
    content="true",
  )
  inspect(svg.contains("animation:a1 4s linear infinite"), content="true")
}

///|
test "keyframes for three frames" {
  let r = @Film.Reel::new(title="t")
  r.snap("a", tiny_png, hold=1.0, fade=1.0)
  r.snap("b", tiny_png, hold=1.0, fade=1.0)
  r.snap("c", tiny_png, hold=1.0, fade=1.0)
  // frame b: start 1s, full 2s, next full 4s; total = 5 + 1 wrap = 6s
  let svg = r.to_svg()
  inspect(
    svg.contains(
      "@keyframes a1{0%{opacity:0}16.667%{opacity:0}33.333%{opacity:1}66.667%{opacity:1}66.668%{opacity:0}100%{opacity:0}}",
    ),
    content="true",
  )
}

///|
test "svg has one image per frame, escaped title and reduced motion" {
  let svg = two_frames().to_svg()
  inspect(svg.contains("<title>Demo &amp; &lt;co&gt;</title>"), content="true")
  inspect(svg.contains("prefers-reduced-motion"), content="true")
  inspect(svg.contains("viewBox=\"0 0 256 128\""), content="true")
  let mut images = 0
  for part in svg.split("<image ") {
    ignore(part)
    images += 1
  }
  inspect(images - 1, content="2")
  inspect(svg.contains("data:image/png;base64,iVBORw0KGgo"), content="true")
  inspect(svg.contains("class=\"cur\""), content="false")
}

///|
test "frames align bottom-center and cursor follows the offset" {
  let r = @Film.Reel::new(title="t")
  r.snap("small", tiny_png, cursor=(10.0, 20.0), click=true)
  r.snap("tall", tall_png)
  let svg = r.to_svg()
  // canvas is 256x256; small frame (256x128) sits at y=128, tall (128x256) at x=64
  inspect(svg.contains("viewBox=\"0 0 256 256\""), content="true")
  inspect(
    svg.contains("x=\"0\" y=\"128\" width=\"256\" height=\"128\""),
    content="true",
  )
  inspect(
    svg.contains("x=\"64\" y=\"0\" width=\"128\" height=\"256\""),
    content="true",
  )
  inspect(
    svg.contains("transform:translate(10px,148px);opacity:1"),
    content="true",
  )
  inspect(svg.contains("class=\"ring\""), content="true")
}
