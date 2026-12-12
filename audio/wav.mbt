///|
/// Normalized RMS amplitude in [0, 1] for each consecutive 10 ms of audio.
/// The final bin may be partial. Duration rounds up to the next millisecond.
pub(all) struct Envelope {
  energy : Array[Double]
  duration_ms : Int32
}

///|
/// Decode little-endian 16-bit PCM WAVE files with one or two channels.
/// Fail with 'invalid_wav' for damaged files and 'unsupported_wav' for
/// formats that would require a different decoder.
pub fn decode_wav(data : Bytes) -> Result[Envelope, String] {
  match parse_wave(data) {
    Ok(wave) => Ok(envelope(wave.pcm, wave.rate, wave.stride))
    Err(code) => Err(code)
  }
}

///|
/// A borrowed PCM payload. Looking up a window should only walk the chunk
/// headers, without computing an envelope over the entire recording.
pub struct Wave {
  pcm : BytesView
  rate : Int32
  stride : Int32
}

///|
pub fn parse_wave(data : Bytes) -> Result[Wave, String] {
  guard data.length() >= 12 &&
    data.has_prefix(b"RIFF") &&
    data[8:].has_prefix(b"WAVE") &&
    data[4:8] is [i32le(size)] &&
    size >= 4 &&
    size <= data.length() - 8 else {
    return Err("invalid_wav")
  }
  let limit = 8 + size
  let mut pos = 12
  let mut format : BytesView? = None
  let mut samples : BytesView? = None
  while pos < limit {
    guard limit - pos >= 8 &&
      data[pos + 4:pos + 8] is [i32le(length)] &&
      length >= 0 &&
      length <= limit - pos - 8 else {
      return Err("invalid_wav")
    }
    let end = pos + 8 + length
    let payload = data[pos + 8:end]
    if data[pos:].has_prefix(b"fmt ") {
      guard format is None else { return Err("invalid_wav") }
      format = Some(payload)
    } else if data[pos:].has_prefix(b"data") {
      guard samples is None else { return Err("invalid_wav") }
      samples = Some(payload)
    }
    // RIFF includes the pad byte in its size but each child excludes it.
    guard length % 2 == 0 || end < limit else { return Err("invalid_wav") }
    pos = end + length % 2
  }
  guard format
    is Some(
      [
        i16le(codec),
        i16le(channels),
        i32le(rate),
        i32le(byte_rate),
        i16le(stride),
        i16le(bits),
        ..,
      ],
    ) &&
    samples is Some(pcm) &&
    !pcm.is_empty() else {
    return Err("invalid_wav")
  }
  guard codec == 1 && bits == 16 && (channels == 1 || channels == 2) else {
    return Err("unsupported_wav")
  }
  guard stride == 2 * channels &&
    pcm.length() % stride == 0 &&
    rate > 0 &&
    rate <= 2147483647 / stride &&
    byte_rate == rate * stride else {
    return Err("invalid_wav")
  }
  guard rate >= 1000 else { return Err("unsupported_wav") }
  Ok({ pcm, rate, stride, })
}

///|
fn envelope(pcm : BytesView, rate : Int32, stride : Int32) -> Envelope {
  let frames = pcm.length() / stride
  let hz = rate.to_int64()
  let duration_ms = ((frames.to_int64() * 1000L + hz - 1L) / hz).to_int()
  let bins = (duration_ms + 9) / 10
  let mut pos = 0
  let energy = Array::makei(bins, bin => {
    // Index from the origin so 11025 Hz and similar rates do not drift.
    let after = ((bin + 1).to_int64() * hz / 100L).to_int()
    let stop = after.min(frames) * stride
    let n = (stop - pos) / 2
    let mut power = 0.0
    while pos < stop {
      // Square each channel before combining to preserve antiphase stereo.
      guard! pcm[pos:] is [i16le(sample), ..]
      power += (sample * sample).to_double()
      pos += 2
    }
    (power / n.to_double()).sqrt() / 32768.0
  })
  { energy, duration_ms, }
}
