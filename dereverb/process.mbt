///|
/// One kernel per crossover. A symmetric triangular FIR with half-width L
/// has weights (L-|n|)/L². The second difference is nonzero at only three
/// positions, so evaluating a band costs constant time per sample, regardless
/// of sample rate. Re-seed each block using the actual neighbouring samples.
fn lowpass(
  input : FixedArray[Double],
  output : FixedArray[Double],
  width : Int32,
  pad : Int32,
  samples : Int32,
  channels : Int32,
) -> Unit {
  let span = width * channels
  let norm = 1.0 / (width * width).to_double()
  for c in 0..<channels {
    let mut sum = 0.0
    let mut delta = 0.0
    // A block can begin halfway through a note. Initialize the centered
    // weighted sum and the difference y[0] - y[-1] from actual samples.
    for j in -width..<width {
      let v = input[(j + pad) * channels + c]
      sum += (width - j.abs()).to_double() * v
      delta += if j < 0 { -v } else { v }
    }
    for j in 0..<samples {
      let i = (j + pad) * channels + c
      let x = input[i]
      output[j * channels + c] = sum * norm
      delta += input[i - span] + input[i + span] - 2.0 * x
      sum += delta
    }
  }
}

///|
const PREDICTION_DELAY : Int32 = 5

///|
/// Predict the late field from energy at least 50 ms old. The exponentially
/// decaying peak corresponds to an approximately 0.8 s decay to -60 dB.
/// Keep sustained and rising sounds at unity. A soft floor avoids silence
/// gating and limits pumping when backing instruments leak into a stem.
fn target_gain(
  power : Double,
  delayed : Double,
  previous_tail : Double,
  amount : Double,
) -> (Double, Double) {
  let tail = (previous_tail * 0.84).max(delayed * 0.15)
  let excess = (tail - power * 0.24).max(0.0)
  let mask = excess / (tail + power * 0.60 + 1.0)
  let gain = 1.0 - 0.84 * amount * mask
  (gain, tail)
}

///|
/// Reduce diffuse late reflections in PCM16 mono/stereo audio. Only the
/// output and input scale with recording length. All bands share gains
/// across the two channels, including for out-of-phase stereo. Strength
/// zero is byte-exact bypass; processed output has a new WAV header.
pub fn process(wav : Bytes, strength~ : Int32 = 50) -> Result[Bytes, String] {
  guard strength >= 0 && strength <= 100 else { return Err("invalid_strength") }
  guard wav.length() <= 134217728 else { return Err("too_long") }
  let wave = match @audio.parse_wave(wav) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard wave.rate >= 8000 && wave.rate <= 96000 else {
    return Err("unsupported_wav")
  }
  if strength == 0 {
    return Ok(wav)
  }
  let channels = wave.stride / 2
  let frames = wave.pcm.length() / wave.stride
  guard @audio.new_pcm_buffer(frames, channels, wave.rate) is Some(output) else {
    return Err("too_long")
  }
  let amount = strength.to_double() / 100.0
  let hop = (wave.rate + 50) / 100
  // -3 dB frequency of a triangle is approximately 0.32 * rate / width.
  let widths : Array[Int32] = []
  for hz in [250, 700, 1900, 5200] {
    let length = (wave.rate * 32 + 50 * hz) / (100 * hz)
    if length >= 2 && widths.last() != Some(length) {
      widths.push(length)
    }
  }
  let pad = widths[0]
  let bands = widths.length() + 1
  let input = FixedArray::make((hop + 2 * pad) * channels, 0.0)
  let lows = FixedArray::makei(widths.length(), _ => {
    FixedArray::make(hop * channels, 0.0)
  })
  let history = FixedArray::make(bands * PREDICTION_DELAY, 0.0)
  let tails = FixedArray::make(bands, 0.0)
  let gains = FixedArray::make(bands, 1.0)
  let mix = FixedArray::make(hop * channels, 0.0)
  let mut slot = 0
  for start = 0; start < frames; start = start + hop {
    let n = (frames - start).min(hop)
    let len = n * channels
    let left = (start - pad).max(0)
    let right = (start + n + pad).min(frames)
    let offset = (left - start + pad) * channels
    input.fill(0.0)
    for j in 0..<((right - left) * channels) {
      let at = left * wave.stride + j * 2
      guard! wave.pcm[at:] is [i16le(sample), ..]
      input[offset + j] = sample.to_double()
    }
    for b, width in widths {
      lowpass(input, lows[b], width, pad, n, channels)
    }
    mix.fill(0.0)
    for b in 0..<bands {
      let high = if b == bands - 1 { input } else { lows[b] }
      let origin = if b == bands - 1 { pad * channels } else { 0 }
      // Subtract consecutive low-passes to get complementary, phase-aligned
      // bands. With unity gain their exact sum is the input.
      let low = lows[(b - 1).max(0)]
      let mut power = 0.0
      for i in 0..<len {
        let sample = high[origin + i] - (if b > 0 { low[i] } else { 0.0 })
        power += sample * sample
      }
      power /= len.to_double()
      let h = slot * bands + b
      let (target, tail) = target_gain(power, history[h], tails[b], amount)
      history[h] = power
      tails[b] = tail
      // Attack preservation: release suppression in one millisecond on a
      // new onset; ramp downward more slowly for falling levels.
      let before = gains[b]
      let opening = target > before
      let after = if opening { target } else { 0.45 * before + 0.55 * target }
      let ramp = if opening { (hop / 10).min(n) } else { n }
      let step = (after - before) / ramp.to_double()
      for j in 0..<n {
        let gain = before + step * (j + 1).min(ramp).to_double()
        for c in 0..<channels {
          let i = j * channels + c
          mix[i] += gain *
            (high[origin + i] - (if b > 0 { low[i] } else { 0.0 }))
        }
      }
      gains[b] = after
    }
    for j in 0..<len {
      let v = mix[j].round().to_int().clamp(min=-32768, max=32767)
      output.write_uint16_le(v.to_uint16())
    }
    slot = (slot + 1) % PREDICTION_DELAY
  }
  Ok(output.to_bytes())
}
