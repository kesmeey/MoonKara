///|
/// Horizontal advances in thousandths of a full-width kana cell for
/// U+0020..U+007E. Measured from the default Noto Sans CJK JP Regular/Bold
/// faces. Other fonts without metrics retain the renderer-safe line guide.
let ascii_regular : Array[Int32] = [
  224, 323, 474, 555, 555, 921, 680, 278, 338, 338, 467, 555, 278, 347, 278, 392,
  555, 555, 555, 555, 555, 555, 555, 555, 555, 555, 278, 278, 555, 555, 555, 474,
  946, 608, 657, 638, 688, 589, 552, 689, 728, 293, 535, 646, 543, 812, 723, 742,
  633, 742, 635, 596, 599, 721, 575, 878, 573, 531, 603, 338, 392, 338, 555, 559,
  606, 563, 618, 510, 620, 554, 325, 564, 607, 275, 275, 552, 284, 926, 610, 606,
  620, 620, 388, 468, 377, 607, 521, 802, 498, 521, 475, 338, 270, 338, 555,
]

///|
let ascii_bold : Array[Int32] = [
  227, 370, 574, 590, 590, 963, 740, 325, 378, 378, 507, 590, 325, 370, 325, 387,
  590, 590, 590, 590, 590, 590, 590, 590, 590, 590, 325, 325, 590, 590, 590, 514,
  1007, 641, 681, 656, 714, 615, 585, 717, 757, 330, 568, 686, 578, 853, 749, 770,
  667, 770, 682, 624, 625, 748, 619, 915, 627, 580, 613, 378, 387, 378, 590, 567,
  626, 591, 644, 527, 644, 581, 372, 597, 640, 304, 306, 604, 315, 964, 641, 626,
  644, 644, 436, 495, 421, 637, 576, 863, 562, 574, 511, 378, 296, 378, 590,
]

///|
fn advance(text : String, bold : Bool) -> Int32 {
  let widths = if bold { ascii_bold } else { ascii_regular }
  let mut total = 0
  for c in text {
    total += if c is (' '..<='~') { widths[c.to_int() - 32] } else { 1000 }
  }
  total
}

///|
/// ASS accepts decimal scale percentages. Retain one decimal place for
/// proportional text while preserving the old integer form for CJK.
fn scale_string(tenths : Int32) -> String {
  if tenths % 10 == 0 {
    (tenths / 10).to_string()
  } else {
    "\{tenths/10}.\{tenths%10}"
  }
}
