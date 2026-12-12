///|
const FFT : Int32 = 4096

///|
const HOP : Int32 = 1024

///|
const BINS : Int32 = 1024

///|
const ROWS : Int32 = 512

///|
const MARGIN : Int32 = 16

///|
const STEP : Int32 = (ROWS - MARGIN * 2) * HOP

///|
const CHANNEL_SIZE : Int32 = ROWS * BINS

///|
const HZ : Int32 = 44100

///|
/// Scratch space and shared lookup tables for all frames of one track.
priv struct Plan {
  re : FixedArray[Double]
  im : FixedArray[Double]
  cosine : FixedArray[Double]
  sine : FixedArray[Double]
  window : FixedArray[Double]
  reversed : FixedArray[Int32]
}

///|
fn plan() -> Plan {
  let delta = 2.0 * @math.PI / FFT.to_double()
  let cosine = FixedArray::makei(FFT, i => @math.cos(delta * i.to_double()))
  let sine = FixedArray::makei(FFT / 2, i => @math.sin(delta * i.to_double()))
  let reversed = FixedArray::make(FFT, 0)
  for i in 1..<FFT {
    reversed[i] = (reversed[i / 2] >> 1) | (i % 2 * (FFT / 2))
  }
  {
    re: FixedArray::make(FFT, 0.0),
    im: FixedArray::make(FFT, 0.0),
    cosine,
    sine,
    window: FixedArray::makei(FFT, i => 0.5 - 0.5 * cosine[i]),
    reversed,
  }
}

///|
/// In-place complex radix-2 transform. Synthesis includes the inverse
/// scale in the overlap-add pass to avoid another traversal.
fn Plan::transform(self : Plan, inverse~ : Bool) -> Unit {
  let re = self.re
  let im = self.im
  let direction = if inverse { 1.0 } else { -1.0 }
  for i in 0..<FFT {
    let j = self.reversed[i]
    if i < j {
      let r = re[i]
      re[i] = re[j]
      re[j] = r
      let s = im[i]
      im[i] = im[j]
      im[j] = s
    }
  }
  let mut half = 1
  while half < FFT {
    let step = FFT / (2 * half)
    for k in 0..<half {
      let wr = self.cosine[k * step]
      let wi = self.sine[k * step] * direction
      let mut i = k
      while i < FFT {
        let j = i + half
        let r = re[j] * wr - im[j] * wi
        let s = im[j] * wr + re[j] * wi
        re[j] = re[i] - r
        im[j] = im[i] - s
        re[i] += r
        im[i] += s
        i += 2 * half
      }
    }
    half *= 2
  }
}
