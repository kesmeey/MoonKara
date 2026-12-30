///|
/// A constant-level signal whose signs carry the timing information.
/// Expand to two different sample rates to exercise the common time base.
fn sync_signs(seed : Int32, n : Int32) -> Array[Int32] {
  let mut s = seed
  Array::makei(n, _ => {
    s = (s * 25173 + 13849) % 65536
    if s >= 32768 {
      6000
    } else {
      -6000
    }
  })
}

///|
fn pcm_probe_wave(samples : Array[Int32], factor : Int32) -> Bytes {
  let pcm = @buffer.Buffer()
  for sample in samples {
    for _ in 0..<factor {
      pcm.write_uint16_le(sample.to_uint16())
    }
  }
  wav(factor * 1000, 1, pcm.to_bytes())
}

///|
fn verify_pair(a : Array[Int32], b : Array[Int32]) -> @audio.Sync {
  let x = pcm_probe_wave(a, 8)
  let y = pcm_probe_wave(b, 3)
  guard! @audio.decode_wav(x) is Ok(first)
  guard! @audio.decode_wav(y) is Ok(second)
  @audio.diagnose(first, second, pcm=(x, y))
}

///|
test "stem waveform verifies sync even when the level curve is flat" {
  let music = sync_signs(3, 5200)
  let voice = sync_signs(115, 5600)
  let mix = music.mapi((i, v) => v + voice[i] * (i / 500 % 2 + 1))
  let r = verify_pair(mix, music)
  assert_eq(r.kind, "fixed")
  assert_eq(r.lag_ms, Some(0))
  assert_true(r.probes.iter().all(p => p.source == "waveform"))
  let late = Array::make(230, 0) + music
  assert_eq(verify_pair(mix, late).lag_ms, Some(230))
  assert_eq(verify_pair(late, mix).lag_ms, Some(-230))
}

///|
test "repetition, DC, silence and unrelated tracks cannot certify a waveform lag" {
  let music = sync_signs(5, 3600)
  let looped = Array::makei(3600, i => music[i % 219])
  assert_eq(verify_pair(looped, looped).kind, "uncertain")
  assert_eq(verify_pair(music, Array::make(3600, 240)).kind, "uncertain")
  assert_eq(verify_pair(music, Array::make(3600, 0)).kind, "uncertain")
  assert_eq(verify_pair(music, sync_signs(216, 3600)).kind, "uncertain")
}

///|
test "waveform changes distinguish an edit from accumulating offsets" {
  let music = sync_signs(4, 8400)
  let edit = music[:4200].to_owned() +
    Array::make(280, 0) +
    music[4200:].to_owned()
  let split = verify_pair(music, edit)
  assert_eq(split.kind, "splice")
  assert_eq(split.change_ms, Some(280))
  let moved = Array::makei(music.length(), i => music[i - 20 * (i / 1200)])
  assert_eq(verify_pair(music, moved).kind, "drift")
}
