///|
test "normalised mono becomes little-endian PCM, clipping both extremes" {
  guard @audio.encode_wav([-2.0, -1.0, -0.5, 0.0, 0.5, 1.0, 2.0], 44100)
    is Ok(data) else {
    fail("encode")
  }
  guard @audio.parse_wave(data) is Ok(w) else { fail("wave header") }
  assert_eq((w.rate, w.stride, data.length()), (44100, 2, 58))
  assert_true(
    w.pcm
    is [
      i16le(-32768),
      i16le(-32768),
      i16le(-16384),
      i16le(0),
      i16le(16384),
      i16le(32767),
      i16le(32767),
    ],
  )
}

///|
test "stereo channel order, duration and envelope survive encoding" {
  let left = FixedArray::make(48000, 0.25F)
  let right = FixedArray::make(48000, -0.25F)
  guard @audio.encode_wav(left, 48000, right~) is Ok(data) else {
    fail("encode")
  }
  guard @audio.parse_wave(data) is Ok(w) else { fail("parse") }
  assert_eq((w.rate, w.stride, data.length()), (48000, 4, 192044))
  assert_true(
    w.pcm is [i16le(8192), i16le(-8192), i16le(8192), i16le(-8192), ..],
  )
  guard @audio.decode_wav(data) is Ok(e) else { fail("decode") }
  assert_eq(e.duration_ms, 1000)
  assert_true(e.energy.all(level => level == 0.25))
}

///|
test "bad input lengths, sample rates and RIFF arithmetic are rejected before allocation" {
  assert_true(@audio.encode_wav([], 44100) is Err("invalid_wav"))
  assert_true(@audio.encode_wav([0.0], 44100, right=[]) is Err("invalid_wav"))
  assert_true(@audio.encode_wav([0.0], 2000) is Err("unsupported_wav"))
  assert_true(
    @audio.encode_wav([0.0], 44100, right=[0.0F / 0.0F]) is Err("invalid_wav"),
  )
  assert_true(@audio.new_pcm_buffer(0, 1, 44100) is None)
  assert_true(@audio.new_pcm_buffer(2, 3, 44100) is None)
  assert_true(@audio.new_pcm_buffer(2, 2, 2147483647) is None)
  assert_true(@audio.new_pcm_buffer(2147483647, 2, 44100) is None)
  assert_true(@audio.new_pcm_buffer(33554433, 2, 44100) is None)
}
