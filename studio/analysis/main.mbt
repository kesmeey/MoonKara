///|
/// Keep full-track signal processing off the UI thread. The input WAV is a
/// structured clone, never a transferred buffer from the editor.
extern "js" fn listen(
  run : (Bytes, String, String, Int32, Bool) -> Unit,
) -> Unit =
  #| run => {self.onmessage=({data})=> {
  #|   try {run(data.wav,data.lyrics,data.locks,data.strength,data.scan)}
  #|   catch { self.postMessage({error:"analysis"}) }
  #| }}

///|
extern "js" fn finish(wav : Bytes, tails : String, events : String) -> Unit =
  #| (wav,tails,events) => self.postMessage({wav,tails,events},wav.length?[wav.buffer]:[])

///|
extern "js" fn failure(code : String) -> Unit =
  #| code => self.postMessage({error:code})

///|
fn main {
  listen(fn(wav, lyrics, locks, strength, scan) {
    let data = if strength == 0 {
      wav
    } else {
      match @dereverb.process(wav, strength~) {
        Ok(result) => result
        Err(code) => {
          failure(code)
          return
        }
      }
    }
    let output = if strength == 0 { b"" } else { data }
    if !scan {
      finish(output, "[]", "[]")
      return
    }
    guard @moonkara.from_lrc(lyrics) is Ok(song) else {
      failure("lyrics")
      return
    }
    let locked : Array[Int32] = @json.from_json(@json.parse(locks)) catch {
      _ => {
        failure("locks")
        return
      }
    }
    let (events, tails) = @live.scan(data, song, locked~)
    finish(
      output,
      @json.to_json(tails).stringify(),
      @json.to_json(events).stringify(),
    )
  })
}
