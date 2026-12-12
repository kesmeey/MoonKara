///|
fn riff(payload : Bytes) -> Bytes {
  let out = @buffer.Buffer()
  out.write_bytesview(b"RIFF")
  out.write_int_le(payload.length() + 4)
  out.write_bytesview(b"WAVE")
  out.write_bytesview(payload)
  out.to_bytes()
}

///|
fn wav(
  rate : Int32,
  channels : Int32,
  pcm : Bytes,
  bits~ : Int32 = 16,
) -> Bytes {
  let out = @buffer.Buffer()
  out.write_bytesview(b"JUNK")
  out.write_int_le(3)
  out.write_bytesview(b"abc\x00")
  out.write_bytesview(b"fmt ")
  out.write_int_le(16)
  out.write_uint16_le(1)
  out.write_uint16_le(channels.to_uint16())
  out.write_int_le(rate)
  out.write_int_le(rate * channels * 2)
  out.write_uint16_le((channels * 2).to_uint16())
  out.write_uint16_le(bits.to_uint16())
  out.write_bytesview(b"data")
  out.write_int_le(pcm.length())
  out.write_bytesview(pcm)
  riff(out.to_bytes())
}

///|
test "decode antiphase stereo and find a pause away from the midpoint" {
  let pcm = @buffer.Buffer()
  for i in 0..<16000 {
    let ms = i / 16
    let sample = if (ms >= 120 && ms < 300) || (ms >= 360 && ms < 820) {
      (16000.0 * @math.sin(2.0 * @math.PI * 440.0 * i.to_double() / 16000.0)).to_int()
    } else {
      0
    }
    pcm.write_uint16_le(sample.to_uint16())
    pcm.write_uint16_le((-sample).to_uint16())
  }
  guard @audio.decode_wav(wav(16000, 2, pcm.to_bytes())) is Ok(audio) else {
    fail("valid stereo WAV rejected")
  }
  assert_eq(audio.duration_ms, 1000)
  assert_eq(audio.energy.length(), 100)
  assert_eq(audio.energy[0], 0.0)
  assert_true(audio.energy[15] > 0.32 && audio.energy[15] < 0.37)
  guard @audio.estimate(audio, 30, 965, 2) is Some(cuts) else {
    fail("no alignment")
  }
  assert_eq(cuts.length(), 3)
  assert_eq(cuts[0], 120)
  assert_true(cuts[1] >= 300 && cuts[1] <= 360)
  assert_eq(cuts[2], 820)
  assert_eq(@audio.estimate(audio, 153, 243, 1), Some([153, 243]))
}

///|
test "fractional bins do not drift or divide by zero" {
  let pcm = b"\x00\x80".repeat(11136)
  guard @audio.decode_wav(wav(11025, 1, pcm)) is Ok(audio) else {
    fail("valid mono WAV rejected")
  }
  assert_eq(audio.duration_ms, 1011)
  assert_eq(audio.energy, Array::make(102, 1.0))
  assert_eq(@audio.estimate(audio, 971, 1200, 1), Some([971, 1011]))
}

///|
test "reject malformed chunks, truncation, partial frames, and unsupported PCM" {
  let good = wav(8000, 1, b"\x00\x00")
  for length in 0..<good.length() {
    assert_true(
      @audio.decode_wav(good[:length].to_owned()) is Err("invalid_wav"),
    )
  }
  for
    invalid in [
      riff(b"data\xff\xff\xff\x7f"),
      riff(b"JUNK\x01\x00\x00\x00a"),
      riff(b"data\x00\x00\x00\x00"),
      wav(8000, 1, b""),
      wav(8000, 2, b"\x00\x00"),
      wav(0, 1, b"\x00\x00"),
    ] {
    assert_true(@audio.decode_wav(invalid) is Err("invalid_wav"))
  }
  assert_true(
    @audio.decode_wav(wav(8000, 1, b"\x00\x00", bits=8))
    is Err("unsupported_wav"),
  )
  assert_true(
    @audio.decode_wav(wav(8000, 3, Bytes::make(6, b'\x00')))
    is Err("unsupported_wav"),
  )
}

///|
test "silence, isolated impulses and flat sustained notes cannot locate a split" {
  let audio : @audio.Envelope = {
    energy: Array::make(50, 0.0),
    duration_ms: 500,
  }
  assert_eq(@audio.estimate(audio, 0, 500, 1), None)
  audio.energy[15] = 1.0
  assert_eq(@audio.estimate(audio, 0, 500, 1), None)
  let flat = { ..audio, energy: Array::make(50, 0.3), }
  assert_eq(@audio.estimate(flat, 0, 500, 2), None)
  assert_eq(@audio.estimate(flat, 100, 139, 1), None)
  assert_eq(@audio.estimate(flat, 0, 500, 2147483647), None)
  assert_eq(@audio.estimate(flat, 0, 500, 0), None)
  assert_eq(@audio.estimate(flat, -1, 250, 1), None)
  assert_eq(@audio.estimate(flat, 500, 900, 1), None)
  assert_eq(@audio.estimate({ ..flat, duration_ms: 510, }, 0, 500, 1), None)
}

///|
test "estimate ordered absolute boundaries at local energy dips" {
  let audio : @audio.Envelope = {
    energy: Array::make(100, 0.45),
    duration_ms: 1000,
  }
  for i in [39, 40, 72, 73] {
    audio.energy[i] = 0.1
  }
  assert_eq(@audio.estimate(audio, 220, 960, 3), Some([220, 400, 730, 960]))
}

///|
test "adjacent search bands cannot assign a whole unit to a long rest" {
  let audio : @audio.Envelope = {
    energy: Array::makei(90, i => if i >= 30 && i < 60 { 0.0 } else { 0.3 }),
    duration_ms: 900,
  }
  guard @audio.estimate(audio, 0, 900, 3) is Some(cuts) else {
    fail("no draft")
  }
  for i in 0..<3 {
    assert_true(cuts[i + 1] - cuts[i] >= 40)
    assert_true(cuts[i] < 300 || cuts[i + 1] > 600)
  }
}
