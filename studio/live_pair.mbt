///|
/// Create a separate two-track monitor without changing the user's active
/// tracks. Unmatched lines and protected timings keep the input version.
fn Studio::live_pair_export(self : Studio) -> Unit {
  let d = self.live
  guard !d.pairs.is_empty() && d.key == self.live_key() else { return }
  let original = self.active_session()
  let s = original.settings
  let tracks : Array[@workspace.Track] = []
  for mix in [true, false] {
    let changed : Map[Int32, Bool] = Map([])
    let mut song = original.song
    let weak = []
    for p in d.pairs {
      let version = if mix { p.a } else { p.b }
      if version is Some(c) &&
        !original.notes.locked.contains(p.row) &&
        song.use_live(p.row, c) is Some(next) {
        song = next
        changed[p.row] = true
        for j in c.weak {
          weak.push((p.row, j))
        }
      }
    }
    weak.append(original.evidence.weak.filter(k => !changed.contains(k.0)))
    let estimated = original.evidence.estimated.filter(i => !changed.contains(i))
    let settings = @ass.style(
      s.base,
      if mix {
        "#FFDA5E"
      } else {
        "#6BFFE4"
      },
      s.size,
      s.guide,
      placement=s.placement,
      effect=s.effect,
      outline=s.outline,
      shadow=s.shadow,
      rim=s.rim,
      fade=s.fade,
      font=s.font,
      anchor=if mix { 8 } else { 2 },
    ).unwrap()
    let name = if mix { "A · " + d.mix_name } else { "B · " + d.stem_name }
    let session = {
      ..original,
      name,
      settings,
      song,
      unit: 0,
      evidence: { weak, estimated, },
    }
    tracks.push({
      session,
      visible: true,
      role: if mix {
        "main"
      } else {
        "duet"
      },
    })
  }
  let comparison : @workspace.Mix = { active: 0, tracks, }
  save("MoonKara.AB.moonkara.json", comparison.encode())
}
