///|
/// Modulated harmonic bursts with several register changes per second.
fn gap_vocal(t : Double) -> Double {
  let note = (t * 5.0).to_int() % 3
  let f = [187.5, 250.0, 343.75][note]
  let gain = if note == 1 { 0.38 } else { 0.95 }
  gain * (tone(t, f) + 0.45 * tone(t, f * 2.0))
}

///|
test "missing vocals survive pauses but do not cross lyrics or tail margins" {
  let samples = FixedArray::makei(96000, i => {
    let t = i.to_double() / 8000.0
    Float::from_double(if t > 2.9 && t < 3.8 { 0.0 } else { gap_vocal(t) })
  })
  let wav = @audio.encode_wav(samples, 8000).unwrap()
  let blocked = [line(6200, 6900), line(0, 500), line(6000, 6500)]
  let hits = Array::makei(60, i => i * 200 + 15)
  for peaks in [hits, []] {
    let result = @live.missing_vocals(wav, blocked, peaks~)
    assert_eq(result.length(), 2)
    assert_true(result[0].start_ms >= 1000 && result[0].end_ms <= 5800)
    assert_true(result[0].start_ms < 1900 && result[0].end_ms > 4800)
    assert_true(result[1].start_ms >= 7400 && result[1].end_ms <= 12000)
    assert_true(result.all(g => g.score > 0 && g.score <= 100))
  }
}

///|
test "concentrated model peaks, held notes and short shouts do not indicate missing lyrics" {
  let hits = Array::makei(20, i => i * 200)
  let held = synthetic(t => tone(t, 250.0))
  let shout = synthetic(t => if t > 0.5 && t < 1.9 { gap_vocal(t) } else { 0.0 })
  for wav in [b"", synthetic(_ => 0.0), held, shout] {
    assert_true(@live.missing_vocals(wav, [], peaks=hits).is_empty())
    assert_true(@live.missing_vocals(wav, []).is_empty())
  }
  let wav = synthetic(gap_vocal)
  let burst = [100, 120, 135, 150, 220, 260, 295, 312, 330, 345, 360]
  assert_true(@live.missing_vocals(wav, [], peaks=burst).is_empty())
  assert_true(
    @live.missing_vocals(wav, [line(-20, 5000)], peaks=hits).is_empty(),
  )
  assert_eq(@live.missing_vocals(wav, [], peaks=hits).length(), 1)
}

///|
test "diffuse crowd noise stays out even when recognition peaks are present" {
  let noise = synthetic(t => tone(t, 250.0), right=t => tone(t, 343.75))
  let hits = Array::makei(40, i => 100 * i)
  assert_true(@live.missing_vocals(noise, [], peaks=hits).is_empty())
}
