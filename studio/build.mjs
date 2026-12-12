// Package the compiled MoonBit entry point, styles and Japanese fixture for file://.
import { readFileSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

process.chdir(fileURLToPath(new URL("../", import.meta.url)));
execFileSync("moon", ["build", "studio", "--target", "js", "--release", "--deny-warn"], { stdio: "inherit" });
const read = path => readFileSync(path, "utf8");
const output = read("studio/index.html")
  .replace("/*STYLES*/", () => read("studio/style.css"))
  .replace("<!--SCENE-->", () => read("studio/night.svg"))
  .replace("<!--EXAMPLE-->", () => read("examples/hoshi.kara.lrc").replace(/<\/script/gi, "<\\/script"))
  .replace("/*PROGRAM*/", () => read("_build/js/release/build/studio/studio.js").replace(/<\/script/gi, "<\\/script"));
writeFileSync("_build/MoonKara.html", output);
console.log("_build/MoonKara.html");
