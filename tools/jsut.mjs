// Local benchmark preparation only. Supply a JSUT-song HTS duration .lab
// from the corpus author. No audio, labels or derived lyrics are bundled.
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

const table = {
  N: "ん", cl: "っ", shi: "し", chi: "ち", tsu: "つ", fu: "ふ", ji: "じ",
  sha: "しゃ", shu: "しゅ", sho: "しょ", cha: "ちゃ", chu: "ちゅ", cho: "ちょ",
  ja: "じゃ", ju: "じゅ", jo: "じょ", kyo: "きょ", nya: "にゃ", pyo: "ぴょ",
  rya: "りゃ", tyu: "ちゅ", wa: "わ", ya: "や", yu: "ゆ", yo: "よ",
};
for (const [prefix, kana] of Object.entries({
  "": "あいうえお", k: "かきくけこ", s: "さしすせそ", t: "たちつてと",
  n: "なにぬねの", h: "はひふへほ", m: "まみむめも", r: "らりるれろ",
  g: "がぎぐげご", z: "ざじずぜぞ", d: "だぢづでど", b: "ばびぶべぼ", p: "ぱぴぷぺぽ",
})) {
  for (let i = 0; i < 5; i++) table[prefix + "aiueo"[i]] = kana[i];
}

function stamp(ms) {
  return String(Math.floor(ms / 60000)).padStart(2, "0") + ":" +
    (ms % 60000 / 1000).toFixed(3).padStart(6, "0");
}
let last = 0, onset = 0, pending = "", lyric = "";
const lines = [];
function flush() {
  assert(!pending, "Dangling consonant at a pause");
  if (lyric) lines.push(lyric + "<" + stamp(last) + ">");
  lyric = "";
}

if (!process.argv[2]) throw Error("Usage: node tools/jsut.mjs todai_child/003.lab");
for (const line of readFileSync(process.argv[2], "utf8").trim().split(/\r?\n/)) {
  const match = line.match(/^(\d+)\s+(\d+)\s+[^-]+-([^+]+)\+/);
  assert(match, "Expected an HTS full-context label with timestamps");
  const [, from, to, phoneme] = match;
  const start = Math.round(Number(from) / 10000), end = Math.round(Number(to) / 10000);
  assert(start === last && end > start, "Non-contiguous label");
  if (["pau", "br", "sil"].includes(phoneme)) {
    flush();
  } else {
    if (!pending) onset = start;
    pending += phoneme;
    if (/^(?:[aiueo]|N|cl)$/.test(phoneme)) {
      assert(Object.hasOwn(table, pending), "Unmapped mora " + pending);
      if (!lyric) lyric = "[" + stamp(onset) + "]";
      lyric += "<" + stamp(onset) + ">" + table[pending];
      pending = "";
    }
  }
  last = end;
}
flush();
assert(lines.length, "No sung frames");
process.stdout.write(lines.join("\n") + "\n");
