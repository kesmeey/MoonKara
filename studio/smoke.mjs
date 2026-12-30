// Test the actual file:// bundle with a disposable Chrome profile. No web server.
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, realpathSync, writeFileSync, rmSync } from "node:fs";
import { fileURLToPath, pathToFileURL } from "node:url";
import { basename, dirname, join } from "node:path";

const build = fileURLToPath(new URL("../_build/", import.meta.url));
const chrome = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe")
  : "google-chrome");

function exercise() {
  const get = id => document.getElementById(id);
  const runtime = Boolean(get("ort-runtime").textContent);
  const click = id => get(id).click();
  const check = (cond, message) => { if (!cond) throw Error(message); };
  try {
    check(get("lines").children.length === 4 && get("units").children.length === 10, "sample");
    check(get("captions").textContent === "夜空に小さな星ひとつ", "preview");
    check(get("movie").hidden && get("movieToggle").hidden && get("picture").dataset.anchor === "2",
      "default backdrop and bottom center subtitles");
    click("liveOpen");
    check(get("liveDialog").open && get("liveRun").disabled && get("liveScan").disabled &&
      get("editionRun").disabled && get("editionLocal").disabled && get("partCreate") &&
      get("live-worker").textContent.length>1000, "offline Live tools require audio");
    click("liveClose");
    click("anchorToggle");
    check(!get("anchorGrid").hidden && get("anchorGrid").children.length === 9, "position picker");
    click("place7");
    check(get("anchorGrid").hidden && get("picture").dataset.anchor === "7", "place at top left");
    click("project");
    check(get("sessionPanel").open && get("sessionExport").textContent.length > 0, "project menu");
    click("sessionClose");
    click("plainOpen");
    check(get("speech").open && !get("plainPane").hidden && get("runPlain").disabled, "plain mode");
    click("speechClose");
    click("source");
    get("input").value = "夜空に小さな星ひとつ\n踏切の音が遠くなる";
    click("update");
    check(!get("raw").open && get("speech").open && !get("plainPane").hidden, "plain text detection");
    check(get("plainInput").value.includes("踏切") && get("plainDraft").disabled, "draft without audio");
    click("timedTab");
    check(get("plainPane").hidden && !get("anchorActions").hidden, "timed mode");
    click("speechClose");
    check(get("lines").children.length === 4, "unconfirmed plain text preserves original");
    click("preferences");
    click("presetAurora");
    check(get("prefsAnchor").value === "7", "preserve position when changing preset");
    check(get("prefsEffect").value === "focus" && get("prefsPlacement").value === "below" &&
      get("prefsSample").querySelector(".guide").textContent === "hoshinokaerimichi", "aurora template");
    click("prefsReset");
    get("prefsGuide").value = "hiragana";
    get("prefsDictionary").value = "夜空";
    click("prefsApply");
    check(get("prefs").open && get("prefsError").textContent.includes("第 1 行"), "invalid dictionary");
    get("prefsDictionary").value = "夜空\tよぞら";
    get("prefsAccent").value = "#aabbff";
    click("prefsApply");
    check(get("captions").querySelector(".guide").textContent === "よぞらにちいさなほしひとつ", "reading");
    check(get("captions").style.getPropertyValue("--accent") === "#AABBFF", "style");
    check(get("picture").dataset.anchor === "2", "reset position");
    click("preferences");
    get("prefsGuide").value = "ruby";
    click("prefsApply");
    check(get("captions").querySelector("rt")?.textContent === "よぞら","furigana");
    click("trackOpen");
    get("newRole").value="harmony";
    get("newText").value="[00:01]星が光る";
    click("trackAdd");
    check(get("trackSelect").value === "1" && get("others").querySelector("ruby"),"simultaneous tracks");
    click("trackOpen");
    get("trackList").querySelector('[data-i="0"]').click();
    const harmony = get("others").cloneNode(true);
    harmony.querySelectorAll("rt").forEach(rt => rt.remove());
    check(get("trackSelect").value === "0" && harmony.textContent === "星が光る","switch track");
    click("preferences");
    click("prefsReset");
    click("prefsApply");
    click("preferences");
    click("prefsReset");
    click("prefsApply");
    click("acoustic");
    check(get("speech").open && get("model").disabled === !runtime && get("allLines").disabled, "model availability");
    check(get("speechGuide").textContent.includes("nextfire-ja.onnx"), "singing model");
    click("speechClose");
    click("stems");
    check(get("splitDialog").open && get("splitChoose").disabled, "separation requires WAV");
    click("splitClose");
    click("anchor");
    check(get("lines").querySelector(".time").textContent === "00:02.500", "calibration");
    click("undo");
    get("start").value = "2400";
    click("apply");
    click("source");
    check(get("input").value.includes("<00:02.400>さ"), "edit");
    get("input").value = "[00:02]雪<00:01>空";
    click("update");
    check(get("raw").open && get("rawError").textContent.includes("第 1 行"), "diagnostic");
    get("input").value = "[00:01]星<img>光";
    click("update");
    check(!get("raw").open && !document.querySelector("img"), "literal lyrics");
    check(get("captions").textContent === "星<img>光", "literal preview");
    click("source");
    get("input").value = "[00:00]きょう\n[00:02]あした";
    click("update");
    check(!get("tlPunch").hidden && get("tlWave").hidden, "silent timeline");
    click("tlPunch");
    check(get("tlPunch").textContent.includes("う") && !get("tlClear").hidden, "next onset");
    get("seek").value = "800";
    get("seek").dispatchEvent(new Event("input"));
    get("seek").dispatchEvent(new KeyboardEvent("keydown", { code: "KeyT", bubbles: true }));
    check(get("tlPunch").hidden && get("units").children.length === 2 &&
      get("start").value === "0" && get("end").value === "800", "tap timing");
    get("tlEdge1").dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowRight", bubbles: true }));
    check(get("start").value === "810" && document.activeElement === get("tlEdge1"), "nudge by 10 ms");
    get("tlEdge1").dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowLeft", shiftKey: true, bubbles: true }));
    check(get("start").value === "809", "nudge by 1 ms");
    click("undo");
    click("undo");
    check(get("end").value === "800", "undo nudges");
    click("undo");
    check(!get("tlPunch").hidden && get("tlClear").hidden &&
      !get("units").querySelector(".piece") && get("captions").textContent === "きょう", "undo entire tap sequence");
    check(get("reviewCount").textContent === "2", "review lists untimed lines");
    click("reviewOpen");
    get("reviewFilter").value = "pending";
    get("reviewFilter").dispatchEvent(new Event("change"));
    get("reviewList").children[1].click();
    check(!get("reviewDialog").open && !get("reviewNote").hidden &&
      get("current").textContent === "00:02.000", "jump to a review finding");
    click("reviewNext");
    check(get("current").textContent === "00:00.000", "review wraps around");
    click("rangeOpen");
    check(!get("rangePane").hidden && get("rangeRun").disabled, "range requires audio and a model");
    click("speechClose");
    click("source");
    get("input").value = "[00:00.000]<00:00.000>あ<00:00.015>い<00:00.500>";
    click("update");
    check(get("units").querySelector(".piece.flagged") &&
      get("lines").querySelector(".line.flagged"), "flag a short unit and its line");
    click("reviewOpen");
    get("reviewFilter").value = "timing";
    get("reviewFilter").dispatchEvent(new Event("change"));
    check(get("reviewList").querySelectorAll("button").length === 1, "timing filter");
    click("reviewClose");
    get("end").value = "120";
    click("apply");
    check(get("reviewCount").hidden && get("reviewNote").hidden, "editing fixes the finding");
    click("undo");
    check(!get("reviewCount").hidden && !get("reviewNote").hidden, "undo restores the finding");
    if (get("reading-lexicon").textContent) {
      check(get("reading-license").textContent.length > 0, "IPADIC notice");
      click("source");
      get("input").value = "[00:00]蜃気楼と眩しい恋人に出会った";
      click("update");
      click("preferences");
      get("prefsGuide").value = "hiragana";
      click("prefsApply");
      check(get("captions").querySelector(".guide").textContent === "しんきろうとまぶしいこいびとにであった", "extended lexicon");
    }
    for (const [lang, label] of [["ja", "歌詞トラック"], ["en", "Lyrics"], ["zh", "歌词轨道"]]) {
      get("language").value = lang;
      get("language").dispatchEvent(new Event("change"));
      check(get("trackTitle").textContent === label, lang);
    }
    document.body.setAttribute("data-result", "passed");
  } catch (error) {
    document.body.setAttribute("data-result", "failed " + error.message);
  } finally {
    // Drop the large WASM and dictionary payloads before serializing the DOM.
    document.querySelectorAll('script[type="text/plain"]').forEach(tag => { tag.textContent = ""; });
  }
}

const scratch = mkdtempSync(join(build, "browser-test-"));
try {
  const html = readFileSync(join(build, "MoonKara.html"), "utf8");
  const file = join(scratch, "test.html");
  writeFileSync(file, html.replace("</body>", () => "<script>(" + exercise.toString() + ")()</script></body>"));
  const result = spawnSync(chrome, [
    "--headless", "--disable-gpu", "--disable-background-networking", "--no-first-run",
    "--user-data-dir=" + join(scratch, "profile"), "--dump-dom", pathToFileURL(file).href,
  ], { encoding: "utf8", windowsHide: true, timeout: 90000, maxBuffer: 4*1024*1024 });
  if (result.error) throw result.error;
  const test = result.stdout.match(/<body data-result="([^"]+)"/)?.[1];
  if (result.status !== 0 || test !== "passed") throw Error(test || result.stderr.slice(-1500));
  console.log("MoonKara offline editor smoke test passed.");
} finally {
  const target = realpathSync(scratch);
  if (dirname(target) === realpathSync(build) && basename(target).startsWith("browser-test-")) {
    rmSync(target, { recursive: true, force: true, maxRetries: 8 });
  }
}
