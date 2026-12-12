///|
test "CTC review measures each target once and groups pronunciation by original unit" {
  let scores = [
    [0.0, 4.0, 3.0],
    [0.0, 4.0, 3.0],
    [0.0, 4.0, 3.0],
    [5.0, 3.0, 5.0],
    [0.0, 4.0, 3.0],
    [0.0, 4.0, 4.0],
    [0.0, 5.0, 3.0],
    [0.0, 4.0, 3.0],
  ]
  let ids = [1, 2, 2, 1, 2, 1]
  let spans : Array[@ctc.Span] = [
    { start_frame: 0, end_frame: 3, },
    { start_frame: 3, end_frame: 4, },
    { start_frame: 4, end_frame: 5, },
    { start_frame: 5, end_frame: 6, },
    { start_frame: 6, end_frame: 7, },
    { start_frame: 7, end_frame: 8, },
  ]
  // First group: one of three, blank ties lose. Second group: one of
  // two, a nonblank tie above the blank counts. Last group: one of one.
  assert_eq(target_hits(scores, ids, spans, 0, 0, 6), 3)
  assert_eq(weak_units(scores, ids, spans, [0, 3, 5]), [0])
  assert_eq(weak_units(scores, ids, spans, [0, 1, 2, 3, 4, 5]), [1, 2, 4])
}

///|
test "a full-song path applies its row offset to spans but not target IDs" {
  let rows = [
    [3.0, 5.0, 0.0],
    [5.0, 0.0, 2.0],
    [0.0, 4.0, 2.0],
    [0.0, 4.0, 6.0],
  ]
  let spans : Array[@ctc.Span] = Array::makei(4, f => {
    start_frame: f,
    end_frame: f + 1,
  })
  assert_eq(weak_units(rows, [2, 1, 2], spans, [0, 1, 2], base=1), [0])
  assert_eq(weak_units(rows, [1, 2], spans, [0, 1], base=2), [])
}
