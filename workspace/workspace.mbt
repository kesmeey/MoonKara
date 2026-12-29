///|
/// Recorded alignment findings. Waveform-dependent checks are recalculated.
#derive(ToJson, FromJson, Eq)
pub(all) struct Evidence {
  weak : Array[(Int32, Int32)]
  estimated : Array[Int32]
}

///|
pub fn no_evidence() -> Evidence {
  { weak: [], estimated: [], }
}

///|
/// A complete editable snapshot, independent of a browser or audio device.
/// The original media and model files are intentionally excluded.
pub(all) struct Session {
  song : @moonkara.Project
  notes : @reading.Notes
  evidence : Evidence
  name : String
  plain : String
  readings : String
  language : @ui.Locale
  settings : @ass.Style
  row : Int32
  unit : Int32
  ms : Int32
}

///|
/// Tracks have independent editable sessions. Visibility affects the picture
/// and export, never whether a session is saved or checked on import.
pub(all) struct Track {
  session : Session
  visible : Bool
  role : String
}

///|
/// Up to four tracks in display order. The active index is zero-based and
/// may refer to a hidden track while another one is visible.
pub(all) struct Mix {
  tracks : Array[Track]
  active : Int32
}

///|
#derive(ToJson, FromJson)
priv struct TrackDocument {
  session : Json
  visible : Bool
  role : String
}

///|
#derive(ToJson, FromJson)
priv struct MixDocument {
  format : String
  version : Int32
  active : Int32
  tracks : Array[TrackDocument]
}

///|
#derive(ToJson, FromJson)
priv struct Appearance {
  base : String
  accent : String
  size : Int32
  guide : String
  effect : String
  placement : String
  anchor : Int32
  outline : Int32
  shadow : Int32
  fade : Int32
  gradient : String
  middle : String
  font : String
  rim : Int32
  countdown : Bool
  alternate : Bool
}

///|
#derive(ToJson, FromJson)
priv struct Document {
  format : String
  version : Int32
  name : String
  lyrics : String
  notes : @reading.Notes
  evidence : Evidence
  plain : String
  readings : String
  language : String
  style : Appearance
  row : Int32
  unit : Int32
  ms : Int32
}

///|
pub fn language_code(locale : @ui.Locale) -> String {
  match locale {
    Zh => "zh"
    Ja => "ja"
    En => "en"
  }
}

///|
fn Session::document(self : Session) -> Json {
  let s = self.settings
  let data : Document = {
    format: "MoonKara",
    version: 1,
    name: self.name,
    lyrics: self.song.to_lrc(),
    notes: self.notes,
    evidence: self.evidence,
    plain: self.plain,
    readings: self.readings,
    language: language_code(self.language),
    style: {
      base: s.base,
      accent: s.accent,
      size: s.size,
      guide: match s.guide {
        Off => "off"
        Hiragana => "hiragana"
        Katakana => "katakana"
        Romaji => "romaji"
        Ruby => "ruby"
        Dual => "dual"
      },
      effect: match s.effect {
        Sweep => "sweep"
        Step => "step"
        Focus => "focus"
      },
      placement: match s.placement {
        Above => "above"
        Below => "below"
      },
      anchor: s.anchor,
      outline: s.outline,
      shadow: s.shadow,
      fade: s.fade,
      gradient: s.gradient,
      middle: s.middle,
      rim: s.rim,
      alternate: s.alternate,
      countdown: s.countdown,
      font: s.font,
    },
    row: self.row,
    unit: self.unit,
    ms: self.ms,
  }
  @json.to_json(data)
}

///|
pub fn Session::encode(self : Session) -> String {
  self.document().stringify()
}

///|
/// A visible main track with no siblings has no extra metadata to store.
/// Keep the original single-track format in that case.
pub fn Mix::encode(self : Mix) -> String {
  if self.active == 0 &&
    self.tracks is [{ session, visible: true, role: "main", }] {
    return session.encode()
  }
  let d : MixDocument = {
    format: "MoonKara",
    version: 2,
    active: self.active,
    tracks: self.tracks.map(t => {
      session: t.session.document(),
      visible: t.visible,
      role: t.role,
    }),
  }
  @json.to_json(d).stringify()
}

///|
fn Appearance::validate(self : Appearance) -> @ass.Style? {
  let guide : @ass.Guide = match self.guide {
    "off" => Off
    "hiragana" => Hiragana
    "katakana" => Katakana
    "romaji" => Romaji
    "ruby" => Ruby
    "dual" => Dual
    _ => return None
  }
  let effect : @ass.Effect = match self.effect {
    "sweep" => Sweep
    "step" => Step
    "focus" => Focus
    _ => return None
  }
  let placement : @ass.Placement = match self.placement {
    "above" => Above
    "below" => Below
    _ => return None
  }
  @ass.style(
    self.base,
    self.accent,
    self.size,
    guide,
    effect~,
    placement~,
    anchor=self.anchor,
    outline=self.outline,
    shadow=self.shadow,
    fade=self.fade,
    gradient=self.gradient,
    middle=self.middle,
    rim=self.rim,
    countdown=self.countdown,
    alternate=self.alternate,
    font=self.font,
  )
}

///|
/// Validate all fields before the caller replaces any editor state. Reuse the
/// normal project, dictionary and style validators for imported files.
fn decode_session(
  json : Json,
) -> Result[(Session, Map[String, String]), String] {
  guard json is Object(root) &&
    !root.contains("tracks") &&
    !root.contains("active") &&
    root.get("style") is Some(Object(fields)) else {
    return Err("format")
  }
  // Fill only missing fields. Explicit nulls and malformed values must
  // still reach the same strict validators as values in a new file.
  for
    (key, fallback) in [
      ("anchor", 2),
      ("outline", 4),
      ("shadow", 1),
      ("fade", 0),
      ("rim", 0),
    ] {
    if !fields.contains(key) {
      fields[key] = @json.to_json(fallback)
    }
  }
  for key in ["countdown", "alternate"] {
    if !fields.contains(key) {
      fields[key] = @json.to_json(false)
    }
  }
  if !fields.contains("font") {
    fields["font"] = @json.to_json("Noto Sans CJK JP")
  }
  if !fields.contains("middle") {
    fields["middle"] = @json.to_json("")
  }
  if !fields.contains("gradient") {
    fields["gradient"] = ""
  }
  if !root.contains("notes") {
    root["notes"] = @json.to_json(@reading.empty_notes())
  }
  if !root.contains("evidence") {
    root["evidence"] = @json.to_json(no_evidence())
  }
  let d : Document = @json.from_json(json) catch { _ => return Err("format") }
  guard d.format == "MoonKara" && d.version == 1 else { return Err("format") }
  let language : @ui.Locale = match d.language {
    "zh" => Zh
    "ja" => Ja
    "en" => En
    _ => return Err("format")
  }
  guard d.style.validate() is Some(settings) else { return Err("style") }
  guard @reading.dictionary(d.readings) is Ok(words) else {
    return Err("readings")
  }
  // The normalized representation includes optional standalone stop rows.
  guard @moonkara.from_lrc(d.lyrics) is Ok(song) && song.to_lrc() == d.lyrics else {
    return Err("lyrics")
  }
  guard d.row >= 0 &&
    d.row < song.cues.length() &&
    d.unit >= 0 &&
    d.unit < song.cues[d.row].marks.length().max(1) &&
    d.ms >= 0 else {
    return Err("position")
  }
  let mut prev = -1
  let mut end = 0
  for p in d.notes.pins {
    guard p.row >= 0 &&
      p.row < song.cues.length() &&
      p.row >= prev &&
      (p.row != prev || p.at >= end) &&
      p.fits(song.cues[p.row].text) else {
      return Err("pin")
    }
    prev = p.row
    end = p.at + p.word.length()
  }
  prev = -1
  for row in d.notes.locked {
    guard row > prev &&
      row < song.cues.length() &&
      !song.cues[row].marks.is_empty() else {
      return Err("lock")
    }
    prev = row
  }
  let seen : Map[(Int32, Int32), Bool] = Map([])
  for key in d.evidence.weak {
    guard song.cues.get(key.0) is Some(cue) &&
      cue.marks.get(key.1) is Some(_) &&
      !seen.contains(key) else {
      return Err("evidence")
    }
    seen[key] = true
  }
  for row in d.evidence.estimated {
    guard song.cues.get(row) is Some(cue) &&
      !cue.marks.is_empty() &&
      !seen.contains((row, -1)) else {
      return Err("evidence")
    }
    seen[(row, -1)] = true
  }
  let session : Session = {
    evidence: d.evidence,
    song,
    notes: d.notes,
    name: d.name,
    plain: d.plain,
    readings: d.readings,
    language,
    settings,
    row: d.row,
    unit: d.unit,
    ms: d.ms,
  }
  Ok((session, words))
}

///|
/// Decode each session exactly once. Keep the selected dictionary for
/// single-track consumers such as batch style import.
fn decode_checked(
  source : String,
) -> Result[(Mix, Map[String, String]), String] {
  let json = @json.parse(
    source.trim_start(chars="\u{FEFF}"),
    reject_duplicate_keys=true,
  ) catch {
    _ => return Err("format")
  }
  guard json is Object(root) else { return Err("format") }
  guard root.get("tracks") is Some(Array(items)) else {
    return match decode_session(json) {
      Err(reason) => Err(reason)
      Ok((session, words)) =>
        Ok(
          (
            { tracks: [{ session, visible: true, role: "main", }], active: 0, },
            words,
          ),
        )
    }
  }
  guard items.length() >= 1 && items.length() <= 4 else { return Err("tracks") }
  let d : MixDocument = @json.from_json(json) catch {
    _ => return Err("format")
  }
  guard d.format == "MoonKara" && d.version == 2 && !root.contains("lyrics") else {
    return Err("format")
  }
  guard d.active >= 0 && d.active < items.length() else {
    return Err("position")
  }
  guard d.tracks.any(t => t.visible) else { return Err("tracks") }
  let tracks : Array[Track] = []
  let mut selected : Map[String, String] = Map([])
  for i, t in d.tracks {
    guard t.role is ("main" | "translation" | "harmony" | "duet") else {
      return Err("tracks")
    }
    match decode_session(t.session) {
      Err(reason) => return Err(reason)
      Ok((session, words)) => {
        tracks.push({ session, visible: t.visible, role: t.role, })
        if i == d.active {
          selected = words
        }
      }
    }
  }
  Ok(({ tracks, active: d.active, }, selected))
}

///|
pub fn decode_mix(source : String) -> Result[Mix, String] {
  match decode_checked(source) {
    Ok((mix, _)) => Ok(mix)
    Err(reason) => Err(reason)
  }
}

///|
/// Load the selected session only after every track has been checked.
pub fn decode(
  source : String,
) -> Result[(Session, Map[String, String]), String] {
  match decode_checked(source) {
    Ok((mix, words)) => Ok((mix.tracks[mix.active].session, words))
    Err(reason) => Err(reason)
  }
}
