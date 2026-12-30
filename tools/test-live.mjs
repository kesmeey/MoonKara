// Optional native CLI regression. Only generated PCM, no models or FFmpeg.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

process.chdir(fileURLToPath(new URL("../", import.meta.url)));
const cli = resolve(process.argv[2] || "dist/MoonKara.exe");
const dir = mkdtempSync(resolve("_build/live-"));
const project = resolve("examples/ramune/ramune-stage.moonkara.json");
const original = readFileSync(project);
function run(args, ok = true) {
  const p = spawnSync(cli, args, { cwd: dir, windowsHide: true, timeout: 30000, encoding: "utf8" });
  if (p.error) throw p.error;
  assert.equal(p.status === 0, ok, args.join(" ") + "\n" + p.stderr);
}

function wave(rate, channels, seconds, sample) {
  const frames = Math.round(rate * seconds);
  const bytes = Buffer.alloc(44 + frames * channels * 2);
  bytes.write("RIFF");
  bytes.write("WAVEfmt ", 8);
  bytes.write("data", 36);
  for (const [offset, n] of [[4, bytes.length - 8], [16, 16], [24, rate],
    [28, rate * channels * 2], [40, bytes.length - 44]]) bytes.writeUInt32LE(n, offset);
  for (const [offset, n] of [[20, 1], [22, channels], [32, channels * 2], [34, 16]])
    bytes.writeUInt16LE(n, offset);
  for (let i = 0; i < frames; i++) {
    const value = Math.round(15000 * sample(i / rate));
    bytes.writeInt16LE(value, 44 + i * channels * 2);
    if (channels === 2) bytes.writeInt16LE(-value, 46 + i * 4);
  }
  return bytes;
}

// A constant test tone in the pre-roll and across the final 43.200 s cut.
const mono = wave(8000, 1, 44.5, t =>
  (t >= 1.2 && t < 2.2) || (t >= 42.4 && t < 43.8) ? Math.sin(2 * Math.PI * 220 * t) : 0);
const stereo = wave(16000, 2, 1.25, t =>
  Math.sin(2 * Math.PI * 300 * t) * (t < .5 ? 1 : .25 * Math.exp(-10 * (t - .5))));
const mix = "音声 01.wav", stem = "声 02.wav";
const file = name => join(dir, name);
writeFileSync(file(mix), mono);
writeFileSync(file(stem), stereo);
run(["--lang", "ja", "live", project, mix, "確認 01.json"]);
const report = readFileSync(file("確認 01.json"), "utf8");
const data = JSON.parse(report);
assert(Array.isArray(data.splits) && Array.isArray(data.gaps));
assert.equal(data.format, "MoonKara.Live");
assert.equal(data.version, 1);
assert.deepEqual([data.sample_rate, data.channels, data.duration_ms, data.active, data.dereverb],
  [8000, 1, 44500, 0, 0]);
assert(Array.isArray(data.events));
assert(data.events.some(e => e.row === -1 && e.start_ms <= 1300 && e.end_ms >= 2100 &&
  e.end_ms < 4400 && ["voice", "shout"].includes(e.kind) && e.score > 0 && e.score <= 100));
assert.equal(data.tails.length, 1);
const tail = data.tails[0];
assert.equal(tail.row, 7);
assert.equal(tail.old_ms, 43200);
assert(Math.abs(tail.end_ms - 43800) <= 50);
assert(tail.score > 0 && tail.score <= 100);
assert(!report.includes(mix) && !report.includes(JSON.parse(original).name));

run(["dereverb", mix, "bypass.wav", "0"]);
assert.deepEqual(readFileSync(file("bypass.wav")), mono);
run(["--lang", "zh", "dereverb", stem, "default.wav"]);
run(["dereverb", stem, "half.wav", "50"]);
run(["dereverb", stem, "strong.wav", "100"]);
const mild = readFileSync(file("default.wav")), strong = readFileSync(file("strong.wav"));
assert.deepEqual(mild, readFileSync(file("half.wav")));
function energy(wav, start, end) {
  let energy = 0;
  for (let i = start; i < end; i++) energy += wav.readInt16LE(44 + 4 * i) ** 2;
  return energy;
}
for (const dry of [mild, strong]) {
  assert.equal(dry.length, stereo.length);
  assert.deepEqual(dry.subarray(0, 44), stereo.subarray(0, 44));
  assert(energy(dry, 1000, 7200) > energy(stereo, 1000, 7200) * .95);
  for (let i = 44; i < dry.length; i += 4)
    assert(Math.abs(dry.readInt16LE(i) + dry.readInt16LE(i + 2)) <= 1);
}
assert(energy(strong, 8400, 11000) < energy(mild, 8400, 11000));
assert(energy(mild, 8400, 11000) < energy(stereo, 8400, 11000));
run(["--lang", "en", "live", project, stem, "filtered.json", "--dereverb", "50"]);
const filtered = JSON.parse(readFileSync(file("filtered.json")));
assert.deepEqual([filtered.sample_rate, filtered.channels, filtered.duration_ms, filtered.dereverb],
  [16000, 2, 1250, 50]);
run(["live", project, "default.wav", "preprocessed.json"]);
assert.deepEqual({ ...filtered, dereverb: 0 }, JSON.parse(readFileSync(file("preprocessed.json"))));

// Failures and name conflicts must leave inputs and earlier outputs intact.
writeFileSync(file("broken.wav"), mono.subarray(0, 100));
writeFileSync(file("broken.json"), "{}");
for (const args of [
  ["live", project, stem, "確認 01.json"], ["dereverb", mix, "default.wav"],
  ["dereverb", stem, stem], ["live", project, "broken.wav", "bad.json"],
  ["live", "broken.json", stem, "bad.json"], ["dereverb", "broken.wav", "bad.wav"],
  ["live", project, mix, "bad.json", "--dereverb", "101"],
  ["dereverb", mix, "bad.wav", "-1"], ["dereverb", mix, "bad.wav", "0.5"]
]) run(args, false);
for (const name of ["bad.json", "bad.wav"]) assert(!existsSync(file(name)));
assert.deepEqual(readFileSync(file(stem)), stereo);
assert.deepEqual(readFileSync(file(mix)), mono);
assert.deepEqual(readFileSync(project), original);
assert.deepEqual(readFileSync(file("default.wav")), mild);
assert.equal(readFileSync(file("確認 01.json"), "utf8"), report);
assert(!readdirSync(dir).some(s => s.startsWith(".moonkara-")));
console.log("Live report, held release, stereo decay, strength, validation and overwrite checks passed.", dir);
