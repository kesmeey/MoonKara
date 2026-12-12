///|
test "16 kHz slice excludes neighboring samples and normalizes only the window" {
  let pcm = @buffer.Buffer()
  for i in 0..<1600 {
    // Center the requested segment on a large DC value.
    let v = if i < 592 || i >= 992 {
      -32768
    } else if i % 2 == 0 {
      30000
    } else {
      29800
    }
    pcm.write_uint16_le(v.to_uint16())
  }
  let data = wav(16000, 1, pcm.to_bytes())
  guard @audio.samples16k(data, 37, 62) is Some(window) else {
    fail("25 ms window rejected")
  }
  assert_eq(window.length(), 400)
  for i, v in window {
    assert_eq(v.to_double(), if i % 2 == 0 { 1.0 } else { -1.0 })
  }
  assert_true(@audio.samples16k(data, 37, 61) is None)
  assert_true(@audio.samples16k(data, 0, 37) is None)
  assert_true(@audio.samples16k(data, 62, 100) is None)
}

///|
test "48 kHz stereo downmix integrates high-frequency variation across each triplet" {
  let pcm = @buffer.Buffer()
  for i in 0..<400 {
    let left = if i % 2 == 0 { 4000 } else { -4000 }
    let right = if i % 4 < 2 { 4000 } else { -4000 }
    for ripple in [-6000, 3000, 3000] {
      pcm.write_uint16_le((left + ripple).to_uint16())
      pcm.write_uint16_le(right.to_uint16())
    }
  }
  let data = wav(48000, 2, pcm.to_bytes())
  guard @audio.samples16k(data, 0, 1000) is Some(window) else {
    fail("stereo rejected")
  }
  assert_eq(window.length(), 400)
  let expected = [2.0.sqrt(), 0.0, 0.0, -2.0.sqrt()]
  for i, v in window {
    assert_true((v.to_double() - expected[i % 4]).abs() < 0.000001)
  }
}

///|
test "non-integer rate ratio preserves phase over a shifted full second" {
  let pcm = @buffer.Buffer()
  let cycle = @math.PI * 2.0 * 100.0
  for i in 0..<47000 {
    let v = 1200.0 + 10000.0 * @math.sin(cycle * i.to_double() / 44100.0)
    pcm.write_uint16_le(v.to_int().to_uint16())
  }
  let data = wav(44100, 1, pcm.to_bytes())
  guard @audio.samples16k(data, 37, 1037) is Some(window) else {
    fail("fractional start rejected")
  }
  assert_eq(window.length(), 16000)
  let mut sum = 0.0
  let mut energy = 0.0
  for i, v in window {
    let t = 0.037 + (i.to_double() + 0.5) / 16000.0 - 0.5 / 44100.0
    let x = v.to_double()
    assert_true((x - 2.0.sqrt() * @math.sin(cycle * t)).abs() < 0.002)
    sum += x
    energy += x * x
  }
  assert_true((sum / 16000.0).abs() < 0.000001)
  assert_true((energy / 16000.0 - 1.0).abs() < 0.000001)
}

///|
test "8 kHz linear interpolation stops at the requested edge and actual EOF" {
  let pcm = @buffer.Buffer()
  for i in 0..<200 {
    let v = if i % 2 == 0 { -3000 } else { 3000 }
    pcm.write_uint16_le(v.to_uint16())
  }
  let short = wav(8000, 1, pcm.to_bytes())
  pcm.write_uint16_le(32767)
  let extra = wav(8000, 1, pcm.to_bytes())
  guard @audio.samples16k(short, 0, 200) is Some(a) &&
    @audio.samples16k(extra, 0, 25) is Some(b) else {
    fail("upsampling failed")
  }
  assert_eq(a.length(), 400)
  assert_eq(b.length(), 400)
  for i in 0..<400 {
    assert_eq(a[i], b[i])
  }
  let mid = (a[0].to_double() + a[2].to_double()) / 2.0
  assert_true((mid - a[1].to_double()).abs() < 0.000001)
  assert_eq(a[398], a[399])
}

///|
test "reject malformed, silent and out-of-range model windows" {
  let good = wav(16000, 1, b"\x00\x80\xff\x7f".repeat(800))
  for
    bounds in [
      (-1, 25),
      (0, 0),
      (30, 25),
      (0, 30001),
      (100, 200),
      (76, 101),
      (2147483599, 2147483647),
    ] {
    assert_true(@audio.samples16k(good, bounds.0, bounds.1) is None)
  }
  for
    bad in [
      good[:good.length() - 1].to_owned(),
      wav(16000, 1, b"\x00\x00".repeat(400)),
      wav(16000, 1, b"\x80\x7f".repeat(400)),
      wav(16000, 1, b"\x01\x00\xff\xff".repeat(200)),
      wav(16000, 1, b"\x00\x80\xff\x7f".repeat(200), bits=8),
      wav(16000, 2, b"\xe8\x03\x18\xfc".repeat(400)),
      wav(48000, 1, b"\x00\x80\x00\x10\x00\x40".repeat(400)),
    ] {
    assert_true(@audio.samples16k(bad, 0, 500) is None)
  }
  guard @audio.samples16k(good, 75, 30075) is Some(clipped) else {
    fail("valid tail rejected")
  }
  assert_eq(clipped.length(), 400)
}
