///|
/// One Spleeter track. The input WAV is borrowed and only the current
/// partition's complex phases are kept. Predictions arrive asynchronously.
struct Track {
  internal : Internal
}

///|
priv struct Internal {
  wave : @audio.Wave
  fft : Plan
  spectra_re : FixedArray[Double]
  spectra_im : FixedArray[Double]
  left : FixedArray[Double]
  right : FixedArray[Double]
  voice : @buffer.Buffer
  backing : @buffer.Buffer
  frames : Int32
  blocks : Int32
  mut block : Int32
  mut next : Int32
  mut pending : Bool
}

///|
fn output(wave : @audio.Wave) -> @buffer.Buffer {
  let n = wave.pcm.length()
  let b = @buffer.Buffer(capacity=n + 44)
  b.write_bytesview(b"RIFF")
  b.write_int_le(n + 36)
  b.write_bytesview(b"WAVEfmt ")
  b.write_int_le(16)
  b.write_uint16_le(1)
  b.write_uint16_le((wave.stride / 2).to_uint16())
  b.write_int_le(wave.rate)
  b.write_int_le(wave.rate * wave.stride)
  b.write_uint16_le(wave.stride.to_uint16())
  b.write_uint16_le(16)
  b.write_bytesview(b"data")
  b.write_int_le(n)
  b
}

///|
pub fn prepare(data : Bytes) -> Result[Track, String] {
  let wave = match @audio.parse_wave(data) {
    Ok(wave) => wave
    Err(code) => return Err(code)
  }
  guard wave.rate >= 8000 && wave.rate <= 96000 else {
    return Err("unsupported_wav")
  }
  guard wave.pcm.length() <= 134217728 else { return Err("too_long") }
  let frames = wave.pcm.length() / wave.stride
  let n = ((frames.to_int64() * 44100L + wave.rate.to_int64() - 1L) /
  wave.rate.to_int64()).to_int()
  Ok({
    internal: {
      wave,
      fft: plan(),
      spectra_re: FixedArray::make(CHANNEL_SIZE * 2, 0.0),
      spectra_im: FixedArray::make(CHANNEL_SIZE * 2, 0.0),
      left: FixedArray::make(STEP + 1, 0.0),
      right: FixedArray::make(STEP + 1, 0.0),
      voice: output(wave),
      backing: output(wave),
      frames,
      blocks: (n + STEP - 1) / STEP,
      block: 0,
      next: 0,
      pending: false,
    },
  })
}

///|
pub fn Track::progress(self : Track) -> (Int32, Int32) {
  let t = self.internal
  (t.block, t.blocks)
}

///|
fn sample(wave : @audio.Wave, frame : Int32, ch : Int32) -> Int32 {
  let pos = frame * wave.stride + ch * 2
  guard! wave.pcm[pos:] is [i16le(x), ..]
  x
}

///|
/// Absolute sample positions avoid a fractional-sample drift at joins.
fn Internal::channel(self : Internal, channel : Int32) -> FixedArray[Double] {
  let wave = self.wave
  let scale = wave.rate.to_double() / HZ.to_double()
  let start = self.block * STEP - MARGIN * HOP
  FixedArray::makei(ROWS * HOP + FFT - HOP, i => {
    let pos = (start + i).to_double() * scale
    if pos < 0.0 || pos >= self.frames.to_double() {
      return 0.0
    }
    let frame = pos.to_int()
    let s = sample(wave, frame, channel).to_double()
    let next = sample(wave, (frame + 1).min(self.frames - 1), channel).to_double()
    (s + (pos - frame.to_double()) * (next - s)) / 32768.0
  })
}

///|
/// Spleeter expects magnitudes shaped [2, 1, 512, 1024] at 44.1 kHz.
/// Adjacent blocks share context. Only the center 480 hops are synthesized.
pub fn Track::features(self : Track) -> FixedArray[Float]? {
  let t = self.internal
  guard !t.pending && t.block < t.blocks else { return None }
  let plan = t.fft
  let out = FixedArray::make(CHANNEL_SIZE * 2, Float::from_int(0))
  for ch in 0..<(t.wave.stride / 2) {
    let samples = t.channel(ch)
    for row in 0..<ROWS {
      for j in 0..<FFT {
        plan.re[j] = samples[row * HOP + j] * plan.window[j]
        plan.im[j] = 0.0
      }
      plan.transform(inverse=false)
      let start = ch * CHANNEL_SIZE + row * BINS
      for k in 0..<BINS {
        let x = plan.re[k]
        let y = plan.im[k]
        let i = start + k
        t.spectra_re[i] = x
        t.spectra_im[i] = y
        out[i] = Float::from_double((x * x + y * y).sqrt())
      }
    }
  }
  if t.wave.stride == 2 {
    for i in 0..<CHANNEL_SIZE {
      out[CHANNEL_SIZE + i] = out[i]
    }
  }
  t.pending = true
  Some(out)
}

///|
fn Internal::synthesize(
  self : Internal,
  channel : Int32,
  voice : FixedArray[Float],
  music : FixedArray[Float],
) -> Bool {
  let plan = self.fft
  let out = if channel == 0 { self.left } else { self.right }
  out.fill(0.0)
  // Every synthesized sample has four periodic Hann contributions.
  // Their squared weights sum to exactly 1.5 for a quarter-window hop.
  let norm = 32768.0 / (FFT.to_double() * 1.5)
  for row in (MARGIN - 3)..<(ROWS - MARGIN + 1) {
    let start = channel * CHANNEL_SIZE + row * BINS
    plan.re.fill(0.0)
    plan.im.fill(0.0)
    for k in 0..<BINS {
      let i = start + k
      let v = voice[i].to_double()
      let a = music[i].to_double()
      let mask = (v * v + 5.0e-11) / (v * v + a * a + 1.0e-10)
      guard mask >= 0.0 && mask <= 1.0 else { return false }
      let r = self.spectra_re[i] * mask
      let s = self.spectra_im[i] * mask
      plan.re[k] = r
      plan.im[k] = s
      if k > 0 {
        plan.re[FFT - k] = r
        plan.im[FFT - k] = -s
      }
    }
    plan.transform(inverse=true)
    let offset = (row - MARGIN) * HOP
    for k in (-offset).max(0)..<(STEP + 1 - offset).min(FFT) {
      out[offset + k] += plan.re[k] * norm * plan.window[k]
    }
  }
  true
}

///|
/// Keep the original PCM frame count, sample rate and channels. Quantizing
/// the residual against the actual vocal PCM makes their sum lossless.
pub fn Track::accept(
  self : Track,
  voice : FixedArray[Float],
  music : FixedArray[Float],
) -> Bool {
  let t = self.internal
  guard t.pending &&
    voice.length() == CHANNEL_SIZE * 2 &&
    music.length() == CHANNEL_SIZE * 2 else {
    return false
  }
  let channels = t.wave.stride / 2
  for ch in 0..<channels {
    guard t.synthesize(ch, voice, music) else { return false }
  }
  let scale = HZ.to_double() / t.wave.rate.to_double()
  let origin = t.block * STEP
  while t.next < t.frames {
    let pos = t.next.to_double() * scale - origin.to_double()
    if pos >= STEP.to_double() {
      break
    }
    let idx = pos.to_int()
    let frac = pos - idx.to_double()
    for ch in 0..<channels {
      let track = if ch == 0 { t.left } else { t.right }
      let raw = sample(t.wave, t.next, ch)
      let val = track[idx] + frac * (track[idx + 1] - track[idx])
      let v = val
        .round()
        .to_int()
        .max((-32768).max(raw - 32767))
        .min((32767).min(raw + 32768))
      t.voice.write_uint16_le(v.to_uint16())
      t.backing.write_uint16_le((raw - v).to_uint16())
    }
    t.next += 1
  }
  t.block += 1
  t.pending = false
  true
}

///|
pub fn Track::finish(self : Track) -> (Bytes, Bytes)? {
  let t = self.internal
  guard t.block == t.blocks && t.next == t.frames else { return None }
  Some((t.voice.to_bytes(), t.backing.to_bytes()))
}
