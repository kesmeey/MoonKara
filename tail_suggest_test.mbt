///|
fn tail_fixture(
  release_ms : Int32,
  rate~ : Int32 = 16000,
  mode~ : String = "sustain",
  stereo~ : Bool = false,
) -> Bytes raise {
  let mut seed = 13
  let samples = FixedArray::makei(rate * 2, i => {
    let t = i.to_double() / rate.to_double()
    let ms = t * 1000.0
    let pitch = if mode == "new_pitch" && ms >= 800.0 { 420.0 } else { 220.0 }
    let phase = pitch * t
    let tone = 1.6 * ((phase - phase.floor() - 0.5).abs() - 0.25)
    let x = if ms < 350.0 || ms >= release_ms.to_double() {
      0.0
    } else if mode == "silence" {
      0.01
    } else if mode == "gap" && ms >= 790.0 && ms < 930.0 {
      0.0
    } else if mode == "noise" && ms >= 800.0 {
      seed = (seed * 25173 + 13849) % 65536
      seed.to_double() / 65536.0 - 0.5
    } else if mode == "echo" && ms >= 800.0 {
      tone * 0.25
    } else if mode == "attack" && ms < 800.0 {
      tone * 0.15
    } else {
      tone
    }
    Float::from_double(x)
  })
  let wav = if stereo {
    @audio.encode_wav(samples, rate, right=samples)
  } else {
    @audio.encode_wav(samples, rate)
  }
  guard wav is Ok(data) else { fail("wav") }
  data
}

///|
test "an explicit cutoff inside a held vowel is reviewable and only moves on acceptance" {
  guard @moonkara.from_lrc(
      "[00:00]あ<00:00.4>い<00:00.8>\n[00:00.8]\n[00:01.6]う",
    )
    is Ok(song) else {
    fail("source")
  }
  let original = song.to_lrc()
  for rate in [8000, 16000, 44100, 48000] {
    let wav = tail_fixture(1350, rate~, stereo=rate == 44100)
    guard song.suggest_tails(wav) is [p] else { fail("missing suggestion") }
    assert_eq((p.row, p.old_ms, p.crosses_stop), (0, 800, true))
    assert_true(p.score > 0 && p.score <= 100)
    assert_true((p.end_ms - 1350).abs() <= 50)
    assert_eq(song.to_lrc(), original)
    guard song.apply_tail(p) is Some(applied) else { fail("apply") }
    assert_eq(song.to_lrc(), original)
    assert_eq(applied.cues[0].end_ms, p.end_ms)
    assert_eq(applied.stops.get(0), Some(p.end_ms))
    assert_eq(applied.cues[0].marks.map(m => m.start_ms), [0, 400])
    assert_true(applied.same_timing(song, 1))
    assert_true(applied.apply_tail(p) is None)
    guard @moonkara.from_lrc(applied.to_lrc()) is Ok(copy) else {
      fail("reload")
    }
    assert_eq(copy.to_lrc(), applied.to_lrc())
  }
}

///|
test "untimed lines retain a reviewable bare stop and remain untimed" {
  guard @moonkara.from_lrc("[00:00]月の光\n[00:00.8]") is Ok(song) else {
    fail("input")
  }
  let wav = tail_fixture(1350)
  guard song.suggest_tails(wav) is [p] &&
    song.apply_tail(p) is Some(applied) &&
    @moonkara.from_lrc(applied.to_lrc()) is Ok(again) else {
    fail("round trip")
  }
  assert_eq(again.cues[0].end_ms, p.end_ms)
  assert_eq(again.timed_count(), 0)
}

///|
test "tail proposals reject locked lines and stale timing, lyric and boundary edits" {
  guard @moonkara.from_lrc("[00:00]月<00:00.8>\n[00:01.8]光") is Ok(song) else {
    fail("input")
  }
  let wav = tail_fixture(1450)
  assert_true(song.suggest_tails(wav, locked=[0]).is_empty())
  guard song.suggest_tails(wav) is [p] else { fail("proposal") }
  assert_false(p.crosses_stop)
  assert_true(song.apply_tail(p, locked=[0]) is None)
  for
    input in [
      "[00:00]月<00:00.8>\n[00:01.1]光", "[00:00]<00:00.2>月<00:00.8>\n[00:01.8]光",
      "[00:00]風<00:00.8>\n[00:01.8]光", "[00:00]月<00:00.8>\n[00:01.4]\n[00:01.8]光",
    ] {
    guard @moonkara.from_lrc(input) is Ok(changed) else { fail("edit") }
    assert_true(changed.apply_tail(p) is None)
  }
}

///|
test "future starts cap the release and simultaneous lines need manual review" {
  let wav = tail_fixture(1650)
  guard @moonkara.from_lrc("[00:00]あ<00:00.8>\n[00:01.21]い") is Ok(song) else {
    fail("input")
  }
  guard song.suggest_tails(wav) is [p] else { fail("proposal") }
  assert_true(p.end_ms <= 1210 && p.end_ms >= 1150)
  guard @moonkara.from_lrc("[00:00]あ<00:00.8>\n[00:00]い<00:00.8>")
    is Ok(pair) else {
    fail("pair")
  }
  assert_true(pair.suggest_tails(wav).is_empty())
}

///|
test "do not adopt silence, isolated later notes, fresh attacks, noise, brief tails or low echoes" {
  guard @moonkara.from_lrc("[00:00]あ<00:00.8>") is Ok(song) else {
    fail("input")
  }
  assert_true(song.suggest_tails(b"not a wav").is_empty())
  assert_true(song.suggest_tails(tail_fixture(890)).is_empty())
  assert_true(song.suggest_tails(tail_fixture(680)).is_empty())
  for mode in ["silence", "noise", "gap", "new_pitch", "echo", "attack"] {
    assert_true(
      song.suggest_tails(tail_fixture(1600, mode~)).is_empty(),
      msg=mode,
    )
  }
}

///|
test "unbounded drone and nonadjacent overlap require human timing" {
  let pcm = FixedArray::makei(48000, i => Float::from_int(i % 40 - 20) / 50.0F)
  guard @audio.encode_wav(pcm, 8000) is Ok(drone) else { fail("fixture") }
  guard @moonkara.from_lrc("[00:00]あ<00:00.8>") is Ok(song) else {
    fail("source")
  }
  assert_true(song.suggest_tails(drone).is_empty())
  guard @moonkara.from_lrc(
      "[00:00]あ<00:01.5>\n[00:00.1]い<00:00.2>\n[00:00.4]う<00:00.8>",
    )
    is Ok(overlap) else {
    fail("source")
  }
  assert_true(overlap.suggest_tails(tail_fixture(1500)).is_empty())
}
