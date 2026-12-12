///|
/// A complete editable snapshot, independent of a browser or audio device.
/// The original media and model files are intentionally excluded.
pub(all) struct Session {
  song : @moonkara.Project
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
#derive(ToJson, FromJson)
priv struct Appearance {
  base : String
  accent : String
  size : Int32
  guide : String
  effect : String
  placement : String
  anchor : Int32
}

///|
#derive(ToJson, FromJson)
priv struct Document {
  format : String
  version : Int32
  name : String
  lyrics : String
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
pub fn Session::encode(self : Session) -> String {
  let s = self.settings
  let data : Document = {
    format: "MoonKara",
    version: 1,
    name: self.name,
    lyrics: self.song.to_lrc(),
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
    },
    row: self.row,
    unit: self.unit,
    ms: self.ms,
  }
  @json.to_json(data).stringify()
}

///|
fn Appearance::validate(self : Appearance) -> @ass.Style? {
  let guide : @ass.Guide = match self.guide {
    "off" => Off
    "hiragana" => Hiragana
    "katakana" => Katakana
    "romaji" => Romaji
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
  )
}

///|
/// Validate all fields before the caller replaces any editor state. Reuse the
/// normal project, dictionary and style validators for imported files.
pub fn decode(
  source : String,
) -> Result[(Session, Map[String, String]), String] {
  let json = @json.parse(
    source.trim_start(chars="\u{FEFF}"),
    reject_duplicate_keys=true,
  ) catch {
    _ => return Err("format")
  }
  // Version 1 originally used bottom center. Default only missing fields,
  // so that explicit nulls and other invalid values fail normal validation.
  if json is Object(root) &&
    root.get("style") is Some(Object(fields)) &&
    !fields.contains("anchor") {
    fields["anchor"] = 2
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
  // Saved lyrics contain exactly one timestamped row per line. A repeated
  // anchor in a hand-edited JSON file must not silently change row indices.
  let mut rows = 0
  for c in d.lyrics {
    if c == '\n' {
      rows += 1
    }
  }
  guard @moonkara.from_lrc(d.lyrics) is Ok(song) &&
    rows == song.cues.length() &&
    song.to_lrc() == d.lyrics else {
    return Err("lyrics")
  }
  guard d.row >= 0 &&
    d.row < song.cues.length() &&
    d.unit >= 0 &&
    d.unit < song.cues[d.row].marks.length().max(1) &&
    d.ms >= 0 else {
    return Err("position")
  }
  let session : Session = {
    song,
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
