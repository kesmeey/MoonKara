// Build a reproducible, sorted lexicon. The runtime searches the UTF-8 asset
// using a MoonBit index and doesn't load MeCab or execute any source scripts.
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { join } from "node:path";

const [source, destination] = process.argv.slice(2);
if (!source || !destination) throw Error("Expected source and output directories");
const files = [
  "Adj", "Adnominal", "Adverb", "Auxil", "Conjunction", "Interjection",
  "Noun", "Noun.adjv", "Noun.adverbal", "Noun.demonst", "Noun.nai",
  "Noun.number", "Noun.others", "Noun.verbal", "Verb",
];
const csvDecoder = new TextDecoder("euc-jp", { fatal: true });
const readings = new Map();
for (const file of files) {
  const csv = csvDecoder.decode(readFileSync(join(source, file + ".csv")));
  for (const row of csv.split("\n")) {
    // The fixed source does not quote kanji-initial entries. Skip unrelated
    // punctuation, names, kana-only entries and non-phonetic symbols.
    if (!/^[一-龯〆〇]/.test(row)) continue;
    const fields = row.split(",");
    if (fields.length !== 13) throw Error("Unexpected CSV layout in " + file);
    const word = fields[0], cost = Number(fields[3]), kana = fields[11];
    if (!/^[一-龯々〆〇ぁ-ゖァ-ヶー]{1,24}$/.test(word) ||
        !/^[ァ-ヶ][ァ-ヶー]{0,47}$/.test(kana)) continue;
    if (!Number.isInteger(cost)) throw Error("Invalid cost in " + file);
    if (word.length === 1 && (file === "Verb" || file === "Adj")) continue;
    if (fields[9].includes("文語")) continue;
    const candidates = readings.get(word) ?? new Map();
    candidates.set(kana, Math.min(cost, candidates.get(kana) ?? Infinity));
    readings.set(word, candidates);
  }
}

const rows = [];
for (const word of [...readings.keys()].sort()) {
  const choices = [...readings.get(word)].sort((a, b) => a[1] - b[1]);
  // Context is absent. Require a substantial cost gap for alternative
  // readings, and never choose between ambiguous isolated characters.
  if (choices.length > 1 &&
      (word.length === 1 || choices[1][1] - choices[0][1] < 2500)) continue;
  const hiragana = choices[0][0].replace(/[ァ-ヶ]/g, c => String.fromCharCode(c.charCodeAt(0) - 0x60));
  rows.push(word + "\t" + hiragana + "\n");
}

// The source COPYING has a stray F7 F7 line after the complete ASCII notice.
const license = readFileSync(join(source, "COPYING")).toString("latin1").replace(/\n\xf7\xf7\n$/, "\n");
if (/[^\x00-\x7f]/.test(license) || !license.includes("NO WARRANTY")) throw Error("Invalid copyright notice");
const lexicon = rows.join("");
for (const [name, data] of [["COPYING", license], ["reading.lex", lexicon]]) {
  const hash = createHash("sha256").update(data).digest("hex");
  writeFileSync(join(destination, name), data, { flag: "wx" });
  console.log(name, hash);
}
console.log(rows.length + " Japanese readings");
