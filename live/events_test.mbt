///|
fn synthetic(
  left : (Double) -> Double,
  right? : (Double) -> Double,
  rate~ : Int32 = 8000,
) -> Bytes {
  let a = FixedArray::makei(4 * rate, i => {
    Float::from_double(left(i.to_double() / rate.to_double()))
  })
  match right {
    Some(second) => {
      let b = FixedArray::makei(4 * rate, i => {
        Float::from_double(second(i.to_double() / rate.to_double()))
      })
      @audio.encode_wav(a, rate, right=b).unwrap()
    }
    None => @audio.encode_wav(a, rate).unwrap()
  }
}

///|
fn line(start_ms : Int32, end_ms : Int32) -> @timeline.Cue {
  { start_ms, end_ms, text: "海", marks: [], }
}

///|
fn tone(t : Double, f : Double) -> Double {
  0.3 * @math.sin(2.0 * @math.PI * f * t)
}

///|
test "unreadable data, silence and isolated clicks do not create events" {
  assert_true(@live.detect(b"", []).is_empty())
  assert_true(@live.detect(synthetic(_ => 0.0), []).is_empty())
  let click = synthetic(t => {
    if t > 1.5 && t < 1.59 {
      tone(t, 200.0)
    } else {
      0.0
    }
  })
  assert_true(@live.detect(click, []).is_empty())
}

///|
test "outside-lyric bursts and spatially diffuse crowd-like energy are reviewable" {
  let l = fn(t) {
    if t < 0.6 || (t > 1.5 && t < 2.7) {
      tone(t, 250.0)
    } else {
      0.0
    }
  }
  let r = fn(t) {
    if t < 0.6 {
      tone(t, 250.0)
    } else if t > 1.5 && t < 2.7 {
      tone(t, 330.0)
    } else {
      0.0
    }
  }
  let wav = synthetic(l, right=r, rate=44100)
  let events = @live.detect(wav, [line(0, 600), line(3200, 4000)])
  assert_true(
    events.any(e => {
      e.kind == "cheer" && e.start_ms == 1500 && e.end_ms == 2700 && e.row == -1
    }),
  )
  assert_true(
    events.all(e => e.score > 0 && e.score <= 100 && e.end_ms <= 4000),
  )
  let solo = synthetic(t => {
    if t >= 1.5 && t < 2.7 {
      tone(t, 250.0)
    } else {
      0.0
    }
  })
  assert_true(@live.detect(solo, []).any(e => e.kind == "shout"))
}

///|
test "one pitched voice and its overtones do not constitute a chorus" {
  let wav = synthetic(t => tone(t, 250.0) + tone(t, 500.0))
  assert_true(@live.detect(wav, [line(0, 4000)]).is_empty())
  let blend = synthetic(t => tone(t, 250.0) + tone(t, 343.75))
  assert_true(
    @live.detect(blend, [line(0, 4000)]).any(e => {
      e.kind == "chorus" && e.row == 0
    }),
  )
}

///|
test "a sustained register and spectral shift is flagged; gain alone is ignored" {
  let wav = synthetic(t => {
    if t < 2.0 {
      tone(t, 156.25)
    } else {
      tone(t, 515.625)
    }
  })
  let lines = [line(0, 2000), line(2000, 4000)]
  assert_true(
    @live.detect(wav, lines).any(e => e.kind == "change" && e.row == 1),
  )
  let quieter = synthetic(t => {
    if t < 2.0 {
      tone(t, 156.25)
    } else {
      0.5 * tone(t, 156.25)
    }
  })
  assert_true(@live.detect(quieter, lines).is_empty())
}
