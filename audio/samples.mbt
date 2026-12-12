///|
/// Read one signed PCM frame in native amplitude units before normalization.
fn Wave::mono(self : Wave, frame : Int32) -> Double {
  let pos = frame * self.stride
  guard! self.pcm[pos:] is [i16le(left), ..]
  if self.stride == 2 {
    return left.to_double()
  }
  guard! self.pcm[pos + 2:] is [i16le(right), ..]
  (left + right).to_double() / 2.0
}

///|
/// Prepare [start_ms, end_ms) for a 16 kHz mono acoustic model. Clip the
/// tail to the recording and retain complete output samples only. Center
/// and normalize this window alone. Reject requests over 30 s, fewer than
/// 400 samples, or AC RMS below 0.001 of full scale (including pure DC).
pub fn samples16k(
  data : Bytes,
  start_ms : Int32,
  end_ms : Int32,
) -> FixedArray[Float]? {
  guard start_ms >= 0 && end_ms > start_ms && end_ms - start_ms <= 30000 else {
    return None
  }
  guard parse_wave(data) is Ok(wave) else { return None }
  let hz = wave.rate.to_int64()
  let frames = wave.pcm.length() / wave.stride
  let begin = start_ms.to_int64() * hz
  let limit = (end_ms.to_int64() * hz).min(frames.to_int64() * 1000L)
  guard begin < limit else { return None }
  let count = ((limit - begin) * 16L / hz).to_int()
  guard count >= 400 else { return None }
  let output = FixedArray::make(count, Float::from_int(0))
  // One input frame spans 16000 ticks and one output frame spans
  // wave.rate ticks. Integer phase avoids drift at rates such as 44100 Hz.
  let mut frame = (begin / 1000L).to_int()
  let mut phase = (begin % 1000L).to_int() * 16
  let last = ((limit - 1L) / 1000L).to_int()
  let mut mean = 0.0
  let mut sum_sq = 0.0
  for i in 0..<count {
    let value = if wave.rate > 16000 {
      // Box low-pass: each PCM frame contributes in proportion to its
      // overlap with this output sample, including both fractional edges.
      let mut sum = 0.0
      let mut remaining = wave.rate
      while remaining > 0 {
        let weight = remaining.min(16000 - phase)
        sum += wave.mono(frame) * weight.to_double()
        remaining -= weight
        phase += weight
        if phase == 16000 {
          phase = 0
          frame += 1
        }
      }
      sum / wave.rate.to_double()
    } else {
      let a = wave.mono(frame)
      let y = if phase == 0 || frame == last {
        a
      } else {
        a + (wave.mono(frame + 1) - a) * phase.to_double() / 16000.0
      }
      phase += wave.rate
      if phase >= 16000 {
        phase -= 16000
        frame += 1
      }
      y
    }
    // Welford's update preserves small AC variations on top of a DC offset.
    output[i] = Float::from_double(value)
    let sample = output[i].to_double()
    let diff = sample - mean
    mean += diff / (i + 1).to_double()
    sum_sq += diff * (sample - mean)
  }
  let rms = (sum_sq / count.to_double()).sqrt()
  guard rms >= 32.768 else { return None }
  for i in 0..<count {
    output[i] = Float::from_double((output[i].to_double() - mean) / rms)
  }
  Some(output)
}
