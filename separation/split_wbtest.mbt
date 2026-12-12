///|
fn fixture(rate : Int32, n : Int32, channels : Int32) -> Bytes {
  let b = @buffer.Buffer()
  let size = n * channels * 2
  b.write_bytesview(b"RIFF")
  b.write_int_le(36 + size)
  b.write_bytesview(b"WAVEfmt ")
  b.write_int_le(16)
  b.write_uint16_le(1)
  b.write_uint16_le(channels.to_uint16())
  b.write_int_le(rate)
  b.write_int_le(rate * channels * 2)
  b.write_uint16_le((channels * 2).to_uint16())
  b.write_uint16_le(16)
  b.write_bytesview(b"data")
  b.write_int_le(size)
  for i in 0..<n {
    let x = (12000.0 * @math.sin(i.to_double() * 2.0 * @math.PI / 64.0)).to_int()
    b.write_uint16_le(x.to_uint16())
    if channels == 2 {
      b.write_uint16_le((-x).to_uint16())
    }
  }
  b.to_bytes()
}

///|
test "unsupported audio fails without scheduling inference" {
  assert_true(prepare(b"WAVE") is Err("invalid_wav"))
  assert_true(prepare(fixture(192000, 30, 1)) is Err("unsupported_wav"))
}

///|
test "stereo phase, shape validation, overlap add and lossless residual" {
  let bytes = fixture(44100, 4096, 2)
  guard! prepare(bytes) is Ok(t)
  assert_true(t.progress() == (0, 1))
  assert_true(t.finish() is None)
  guard! t.features() is Some(x)
  assert_true(x.length() == 1048576)
  assert_true(x[MARGIN * BINS + 64].to_double() > 370.0)
  assert_true(t.features() is None)
  assert_false(t.accept(x, []))
  let zero = FixedArray::make(1048576, Float::from_int(0))
  let one = FixedArray::make(1048576, Float::from_int(1))
  assert_true(t.accept(one, zero))
  assert_false(t.accept(one, zero))
  assert_true(t.features() is None)
  guard! t.finish() is Some((voice, backing))
  guard! @audio.parse_wave(voice) is Ok(v)
  guard! @audio.parse_wave(backing) is Ok(b)
  guard! @audio.parse_wave(bytes) is Ok(src)
  assert_true(
    v.stride == 4 && v.rate == 44100 && voice.length() == bytes.length(),
  )
  assert_true(
    b.stride == 4 && b.rate == 44100 && backing.length() == bytes.length(),
  )
  for i in 0..<4096 {
    for ch in 0..<2 {
      assert_true(sample(v, i, ch) + sample(b, i, ch) == sample(src, i, ch))
      if i > 256 && i < 3840 {
        assert_true(sample(b, i, ch).abs() < 10)
      }
    }
  }
}

///|
test "resampling keeps sample count and phase across a non-integral block boundary" {
  let bytes = fixture(8000, 90000, 1)
  guard! prepare(bytes) is Ok(t)
  let one = FixedArray::make(1048576, Float::from_int(1))
  for i in 0..<2 {
    assert_true(t.progress() == (i, 2))
    guard! t.features() is Some(x)
    assert_true(x[0] == x[CHANNEL_SIZE])
    assert_true(t.accept(one, one))
  }
  guard! t.finish() is Some((voice, backing))
  guard! @audio.parse_wave(voice) is Ok(v)
  guard! @audio.parse_wave(backing) is Ok(b)
  guard! @audio.parse_wave(bytes) is Ok(src)
  assert_true(
    v.stride == 2 && v.rate == 8000 && voice.length() == bytes.length(),
  )
  assert_true(
    b.stride == 2 && b.rate == 8000 && backing.length() == bytes.length(),
  )
  for i in 0..<90000 {
    let x = sample(src, i, 0)
    assert_true(sample(v, i, 0) + sample(b, i, 0) == x)
    if i > 256 && i < 89744 {
      assert_true((2 * sample(v, i, 0) - x).abs() < 60)
    }
  }
}
