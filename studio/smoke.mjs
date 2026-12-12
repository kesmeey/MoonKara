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
  // The optional WASM payload need not appear in Chrome's serialized DOM.
  document.querySelectorAll('script[id^="ort-"]').forEach(tag => { tag.textContent = ""; });
  const get = id => document.getElementById(id);
  const click = id => get(id).click();
  const check = (cond, message) => { if (!cond) throw Error(message); };
  try {
    check(get("lines").children.length === 4 && get("units").children.length === 10, "sample");
    check(get("captions").textContent === "夜空に小さな星ひとつ", "preview");
    click("preferences");
    get("prefsGuide").value = "hiragana";
    get("prefsDictionary").value = "夜空";
    click("prefsApply");
    check(get("prefs").open && get("prefsError").textContent.includes("第 1 行"), "invalid dictionary");
    get("prefsDictionary").value = "夜空\tよぞら";
    get("prefsAccent").value = "#aabbff";
    click("prefsApply");
    check(get("captions").querySelector(".guide").textContent === "よぞらにちいさなほしひとつ", "reading");
    check(get("captions").style.getPropertyValue("--accent") === "#AABBFF", "style");
    click("preferences");
    click("prefsReset");
    click("prefsApply");
    click("acoustic");
    check(get("speech").open && get("model").disabled && get("allLines").disabled, "lite editor");
    click("speechClose");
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
    for (const [lang, label] of [["ja", "歌詞トラック"], ["en", "Lyrics"], ["zh", "歌词轨道"]]) {
      get("language").value = lang;
      get("language").dispatchEvent(new Event("change"));
      check(get("trackTitle").textContent === label, lang);
    }
    document.body.setAttribute("data-result", "passed");
  } catch (error) {
    document.body.setAttribute("data-result", "failed " + error.message);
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
  ], { encoding: "utf8", windowsHide: true, timeout: 30000, maxBuffer: 4*1024*1024 });
  if (result.error) throw result.error;
  const test = result.stdout.match(/<body data-result="([^"]+)"/)?.[1];
  if (result.status !== 0 || test !== "passed") throw Error(test || result.stderr.slice(-1500));
  console.log("MoonKara offline editor smoke test passed.");
} finally {
  const target = realpathSync(scratch);
  if (dirname(target) === realpathSync(build) && basename(target).startsWith("browser-test-")) {
    rmSync(target, { recursive: true, force: true, maxRetries: 4 });
  }
}
