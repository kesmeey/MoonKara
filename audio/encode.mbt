///|
/// A new 16-bit PCM WAVE stream, positioned at the beginning of its data
/// chunk. The PCM payload is limited to the separator's 128 MiB budget.
pub fn new_pcm_buffer(
  frames : Int32,
  channels : Int32,
  rate : Int32,
) -> @buffer.Buffer? {
  guard channels is (1 | 2) && rate >= 1000 else { return None }
  let stride = channels * 2
  guard frames > 0 &&
    frames <= 134217728 / stride &&
    rate <= 2147483647 / stride else {
    return None
  }
  let n = frames * stride
  let b = @buffer.Buffer(capacity=n + 44)
  b.write_bytesview(b"RIFF")
  b.write_int_le(n + 36)
  b.write_bytesview(b"WAVEfmt ")
  b.write_int_le(16)
  b.write_uint16_le(1)
  b.write_uint16_le(channels.to_uint16())
  b.write_int_le(rate)
  b.write_int_le(rate * stride)
  b.write_uint16_le(stride.to_uint16())
  b.write_uint16_le(16)
  b.write_bytesview(b"data")
  b.write_int_le(n)
  Some(b)
}

///|
fn quantize(value : Float) -> UInt16 {
  let sample = (value.to_double().clamp(min=-1.0, max=1.0) * 32768.0)
    .round()
    .to_int()
  sample.min(32767).to_uint16()
}

///|
/// Convert decoded channel planes into a local audio track. The size limit
/// includes the header so the result fits the stem separator's input budget.
pub fn encode_wav(
  left : FixedArray[Float],
  rate : Int32,
  right? : FixedArray[Float],
) -> Result[Bytes, String] {
  let frames = left.length()
  let channels = if right is Some(_) { 2 } else { 1 }
  guard rate >= 8000 && rate <= 96000 else { return Err("unsupported_wav") }
  guard frames > 0 else { return Err("invalid_wav") }
  if right is Some(r) && r.length() != frames {
    return Err("invalid_wav")
  }
  guard frames <= (134217728 - 44) / (channels * 2) else {
    return Err("too_long")
  }
  guard new_pcm_buffer(frames, channels, rate) is Some(out) else {
    return Err("invalid_wav")
  }
  for i in 0..<frames {
    guard left[i].is_finite() else { return Err("invalid_wav") }
    out.write_uint16_le(quantize(left[i]))
    if right is Some(r) {
      guard r[i].is_finite() else { return Err("invalid_wav") }
      out.write_uint16_le(quantize(r[i]))
    }
  }
  Ok(out.to_bytes())
}
