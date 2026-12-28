///|
fn sync_test_audio() -> Array[Double] {
  let mut s = 3
  Array::makei(3200, _ => {
    s = (s * 25173 + 13849) % 65536
    (s % 500).to_double() / 1000.0
  })
}

///|
fn compare_test(a : Array[Double], b : Array[Double]) -> @audio.Sync {
  @audio.diagnose({ duration_ms: a.length() * 10, energy: a, }, {
    duration_ms: b.length() * 10,
    energy: b,
  })
}

///|
test "fixed lag ignores level and has an explicit late-positive sign" {
  let a = sync_test_audio()
  let b = Array::make(30, 0.0) + a.map(v => v * 0.04)
  let same = compare_test(a, a)
  assert_eq(same.lag_ms, Some(0))
  assert_eq(compare_test(a, b).lag_ms, Some(300))
  assert_eq(compare_test(b, a).lag_ms, Some(-300))
}

///|
test "inserted rest splits a stable pair, blank input and repeated pulses are ambiguous" {
  let a = sync_test_audio()
  let b = a[:1550].to_owned() + Array::make(40, 0.0) + a[1550:].to_owned()
  let report = compare_test(a, b)
  assert_eq(report.kind, "splice")
  assert_eq(report.change_ms, Some(400))
  assert_eq(compare_test(a, Array::make(a.length(), 0.0)).kind, "uncertain")
  assert_eq(compare_test(a, []).lag_ms, None)
  let pulses = Array::makei(2400, i => if i % 50 < 4 { 1.0 } else { 0.0 })
  assert_eq(compare_test(pulses, pulses).kind, "uncertain")
}

///|
test "lag trends are distinguished from a single splice" {
  let a = sync_test_audio()
  let b = Array::makei(3216, i => a[i * 200 / 201])
  assert_eq(compare_test(a, b).kind, "drift")
}
