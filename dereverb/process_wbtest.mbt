///|
test "centered recurrence equals direct triangular convolution at arbitrary stereo block starts" {
  // Unlike a periodic tone, this asymmetric input exercises nonzero left
  // context, the first difference seed, and independence between channels.
  for width in [2, 7, 56, 123] {
    let n = 137
    let x = FixedArray::makei((n + width * 2) * 2, i => {
      ((i * 73 + i * i * 701) % 65536 - 32768).to_double()
    })
    let y = FixedArray::make(n * 2, 0.0)
    lowpass(x, y, width, width, n, 2)
    for i in 0..<n {
      for c in 0..<2 {
        let mut exact = 0.0
        for j in -width..<width {
          exact += x[(i + width + j) * 2 + c] * (width - j.abs()).to_double()
        }
        exact /= (width * width).to_double()
        assert_true((y[2 * i + c] - exact).abs() < 1.0e-7)
      }
    }
  }
}
