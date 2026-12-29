///|
fn sample(wave : @audio.Wave, frame : Int32, channel~ : Int32 = 0) -> Int32 {
  let pos = wave.stride * frame + channel * 2
  guard! wave.pcm[pos:] is [i16le(v), ..]
  v
}

///|
fn energy(w : @audio.Wave, start : Int32, stop : Int32) -> Double {
  let mut sum = 0.0
  for i in start..<stop {
    let x = sample(w, i).to_double()
    sum += x * x
  }
  sum
}

///|
test "strength is bounded and bypass does not allocate a replacement recording" {
  let input : FixedArray[Float] = [1.0F, -1.0F, 0.0F]
  guard @audio.encode_wav(input, 44100) is Ok(wav) else { fail("source") }
  assert_true(@dereverb.process(wav, strength=0) is Ok(copy) && copy == wav)
  assert_true(@dereverb.process(wav) is Ok(short) && short == wav)
  assert_true(@dereverb.process(wav, strength=-1) is Err("invalid_strength"))
  assert_true(@dereverb.process(wav, strength=101) is Err("invalid_strength"))
  assert_true(@dereverb.process(b"RIFF") is Err("invalid_wav"))
  let strange = @audio.new_pcm_buffer(1, 1, 4000).unwrap()
  strange.write_uint16_le(0)
  assert_true(@dereverb.process(strange.to_bytes()) is Err("unsupported_wav"))
}

///|
test "zero phase survives an off-block impulse and a partial final hop at each sample rate" {
  for rate in [8000, 11025, 16000, 44100, 48000, 96000] {
    let frames = rate / 3 + 23
    let impulse = rate / 4 - 3
    let x = FixedArray::make(frames, 0.0F)
    x[impulse] = 0.9F
    guard @audio.encode_wav(x, rate) is Ok(wav) else { fail("source") }
    guard @dereverb.process(wav, strength=100) is Ok(dst) else {
      fail("process")
    }
    assert_eq(wav, dst)
  }
}

///|
test "late decay reduction scales with strength, preserving sustained energy and antiphase stereo" {
  let rate = 48000
  let n = rate + 123
  let x = FixedArray::makei(n, i => {
    let t = i.to_double() / 48000.0
    let envelope = if i < rate / 2 {
      0.5
    } else {
      0.16 * @math.exp(-10.0 * (t - 0.5))
    }
    Float::from_double(envelope * @math.sin(600.0 * @math.PI * t))
  })
  let right = x.map(v => -v)
  guard @audio.encode_wav(x, rate, right~) is Ok(wav) &&
    @audio.parse_wave(wav) is Ok(source) &&
    @dereverb.process(wav) is Ok(default_wav) &&
    @audio.parse_wave(default_wav) is Ok(mild) &&
    @dereverb.process(wav, strength=100) is Ok(strong_wav) &&
    @audio.parse_wave(strong_wav) is Ok(strong) else {
    fail("stereo")
  }
  assert_eq((strong.rate, strong.stride, strong.pcm.length()), (rate, 4, n * 4))
  assert_true(energy(strong, 2000, 23000) > 0.98 * energy(source, 2000, 23000))
  let tail = energy(source, 25500, 34000)
  assert_true(energy(mild, 25500, 34000) < 0.8 * tail)
  assert_true(energy(strong, 25500, 34000) < 0.45 * tail)
  assert_true(energy(strong, 25500, 34000) < energy(mild, 25500, 34000))
  for i in 0..<n {
    assert_true((sample(strong, i) + sample(strong, i, channel=1)).abs() <= 1)
  }
}
