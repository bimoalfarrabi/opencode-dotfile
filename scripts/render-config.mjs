#!/usr/bin/env node
/**
 * OpenCode dotfiles — config renderer (cross-platform)
 *
 * Reads config/opencode.json.template, substitutes path tokens and env-var
 * placeholders, writes the final opencode.json into the target config dir.
 *
 * Path tokens substituted:
 *   {{OPEN_DESIGN_DIR}}  -> absolute path to the open-design repo (open-design/skills,
 *                           design-systems, apps/daemon MCP server)
 *   {{NODE_BIN}}         -> Node executable (lerd/mise default, else nvm default)
 *   {{REA_MCP_BIN}}      -> rea MCP wrapper (~/.local/bin/rea-mcp[.cmd])
 *   {{AGENTS_SKILLS}}    -> agents skills dir
 *   {{HEADROOM_BIN}}     -> headroom binary path (MCP server; disabled by default)
 *   {{OBSCURA_BIN}}      -> obscura binary path (MCP browser server; see docs/obscura.md)
 *   {{REA_GHIDRA_DIR}}   -> Ghidra install dir for the rea MCP server
 *   {{REA_JAVA_HOME}}    -> JDK home for the rea MCP server
 *   {{WEB_SEARCH_MCP_DIR}} -> web-search MCP checkout (dist/index.js)
 *   {{COMPASS_MCP_BIN}}  -> compass-mcp.exe (Compass browser MCP; WSL only — the
 *                           Windows-mounted path, resolved via /mnt/c)
 *   {{ARGUS_MCP_BIN}}    -> argus.exe (Argus task manager MCP; WSL only — the
 *                           Windows-mounted path, resolved via /mnt/c)
 *   {{SWIFTDL_MCP_BIN}}  -> swiftdl-app.exe (SwiftDL download manager; WSL
 *                           only — the Windows-mounted path, resolved via /mnt/c)
 *   {{SWIFTDL_MCP_SCRIPT}} -> scripts/swiftdl-mcp.mjs (Node MCP bridge that
 *                           talks to SwiftDL's local API and decodes chunked replies)
 *
 * {env:VAR} placeholders are passed through unchanged — OpenCode resolves them
 * from the environment at runtime, which the setup scripts populate from
 * secrets.env.
 */
import { readFileSync, writeFileSync, mkdirSync, existsSync, readdirSync, statSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { join, resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(__dirname, "..");

// ---- Resolve tokens -------------------------------------------------------
const HOME = process.env.HOME
  || process.env.USERPROFILE
  || process.env.HOMEDRIVE + process.env.HOMEPATH;

// Node executable: prefer the lerd-managed Node so MCP servers spawned by the
// agent do not inherit an older Node from the caller's PATH. The lerd default
// version lives in ~/.config/lerd/config.yaml and is installed by mise under
// ~/.local/share/mise/installs/node. Falls back to the nvm default alias
// (Windows/nvm-windows), then to the interpreter running this renderer.
function resolveNodeBin() {
  try {
    const cfg = readFileSync(join(HOME, ".config", "lerd", "config.yaml"), "utf8");
    const block = cfg.match(/(?:^|\n)node:\n((?:[ \t]+.*\n)*)/);
    const pinned = block && block[1].match(/default_version:\s*"?([\w.-]+)"?/);
    if (pinned) {
      // Try the exact version first, then the major (mise keeps a `<major>`
      // symlink that follows the newest patch of that major).
      for (const dir of [pinned[1], pinned[1].split(".")[0]]) {
        const candidate = process.platform === "win32"
          ? join(HOME, ".local", "share", "mise", "installs", "node", dir, "node.exe")
          : join(HOME, ".local", "share", "mise", "installs", "node", dir, "bin", "node");
        if (existsSync(candidate)) return candidate;
      }
    }
  } catch {
    // lerd not configured, or mise has no Node installed for it yet
  }
  try {
    const alias = readFileSync(join(HOME, ".nvm", "alias", "default"), "utf8").trim();
    if (alias) {
      const version = alias.startsWith("v") ? alias : `v${alias}`;
      const candidate = process.platform === "win32"
        ? join(HOME, ".nvm", "versions", "node", version, "node.exe")
        : join(HOME, ".nvm", "versions", "node", version, "bin", "node");
      if (existsSync(candidate)) return candidate;
    }
  } catch {
    // no nvm, or unreadable alias — use the running interpreter
  }
  return process.execPath;
}

const NODE_BIN = process.env.NODE_BIN || resolveNodeBin();
// REA MCP: prefer global `rea` binary (npm -g rea-agents) so that `rea doctor --client opencode`
// considers the registration owned (foreign ownership check looks for CLI script path).
// Fallback to wrapper rea-mcp (manages Node 24) which works but reports foreign in doctor.
function resolveReaMcpBin() {
  const candidates = [
    join(HOME, ".local", "share", "lerd", "node-global", "bin", "rea"),
    join(HOME, ".local", "share", "mise", "shims", "rea"),
    join(HOME, ".local", "bin", "rea-mcp"),
  ];
  for (const c of candidates) {
    if (existsSync(c)) return c;
  }
  return join(HOME, ".local", "bin", process.platform === "win32" ? "rea-mcp.cmd" : "rea-mcp");
}
const REA_MCP_BIN = process.env.REA_MCP_BIN || resolveReaMcpBin();

// open-design location: default to <repo>/open-design; override via env OPEN_DESIGN_DIR
const OPEN_DESIGN_DIR = process.env.OPEN_DESIGN_DIR
  || join(REPO, "open-design");

const AGENTS_SKILLS = join(HOME, ".agents", "skills");

// headroom binary: default to ~/.local/bin/headroom; override via env
const HEADROOM_BIN = process.env.HEADROOM_BIN
  || join(HOME, ".local", "bin", "headroom");

// obscura binary: default to ~/.local/bin/obscura when present (Linux/WSL install
// path), otherwise the bare name so the OS PATH decides — on Windows the release
// zip is unpacked somewhere on PATH and appends .exe itself. Override via env.
const OBSCURA_LOCAL_BIN = join(HOME, ".local", "bin", "obscura");
const OBSCURA_BIN = process.env.OBSCURA_BIN
  || (existsSync(OBSCURA_LOCAL_BIN) ? OBSCURA_LOCAL_BIN : "obscura");

// rea (reverse-engineering) MCP: Ghidra + a JDK, both optional. Empty string
// keeps the JSON valid; the server starts without them and just loses the
// Ghidra-backed tools.
//
// Auto-detect rather than demanding env vars: Ghidra installs as
// <tools dir>/ghidra_<version>_PUBLIC (or ~/ghidra_<version>_PUBLIC), and JDK
// homes are often in ~/.jdks/temurin-* or under SDKMAN. Sort descending so the
// newest version wins when several are present.
function detectVersionedDir(parents, prefix) {
  const found = [];
  for (const parent of parents) {
    if (!existsSync(parent)) continue;
    for (const name of readdirSync(parent)) {
      if (!name.startsWith(prefix)) continue;
      const full = join(parent, name);
      try {
        if (statSync(full).isDirectory()) found.push(full);
      } catch {
        // unreadable entry — skip it rather than fail the render
      }
    }
  }
  return found.sort().pop() || "";
}

const REA_GHIDRA_DIR = process.env.REA_GHIDRA_DIR
  || detectVersionedDir([join(HOME, "tools"), HOME], "ghidra_");

// Prefer mise-managed JDKs 25 -> 21 -> temurin/sdKman
function detectMiseJava() {
  const candidates = [
    join(HOME, ".local", "share", "mise", "installs", "java", "25"),
    join(HOME, ".local", "share", "mise", "installs", "java", "25.0.5.1+2.0.LTS"),
    join(HOME, ".local", "share", "mise", "installs", "java", "25.0"),
    join(HOME, ".local", "share", "mise", "installs", "java", "21"),
    join(HOME, ".local", "share", "mise", "installs", "java", "latest"),
  ];
  for (const c of candidates) {
    if (existsSync(join(c, "bin", "java"))) return c;
    // also try real path if symlink
    try {
      const real = require("node:fs").realpathSync(c);
      if (existsSync(join(real, "bin", "java"))) return real;
    } catch {}
  }
  return "";
}

const REA_JAVA_HOME = process.env.REA_JAVA_HOME
  || detectMiseJava()
  || detectVersionedDir([join(HOME, ".jdks"), join(HOME, ".sdkman", "candidates", "java")], "temurin-")
  || detectVersionedDir([join(HOME, ".sdkman", "candidates", "java")], "");

// Extra bins for MCPs that were bare names and failed ChildProcess.spawn in systemd (PATH minimal)
function resolveBin(name) {
  const candidates = [
    join(HOME, ".local", "share", "lerd", "bin", name),
    join(HOME, ".local", "bin", name),
    join(HOME, ".bun", "bin", name),
    join(HOME, ".cargo", "bin", name),
  ];
  for (const c of candidates) {
    if (existsSync(c)) return c;
  }
  try {
    if (process.platform === "win32") {
      execFileSync("where", [name], { stdio: "ignore" });
      return name;
    } else {
      execFileSync("sh", ["-c", `command -v ${name} >/dev/null 2>&1`], { stdio: "ignore" });
      return name;
    }
  } catch {}
  return "";
}
// Bruno MCP: use npx from lerd-managed Node 24, NOT bunx
// User intentionally doesn't install bun (node managed by lerd/mise).
// npx -y @usebruno/mcp works with Node >= 18, more portable than bunx.
// Fallback: if npx not found, disable bruno.
function resolveNpx() {
  const candidates = [
    join(HOME, ".local", "share", "lerd", "bin", "npx"),
    join(HOME, ".local", "share", "mise", "shims", "npx"),
  ];
  for (const c of candidates) if (existsSync(c)) return c;
  try {
    // if npx on PATH
    execFileSync("sh", ["-c", "command -v npx >/dev/null 2>&1"], {stdio:"ignore"});
    return "npx";
  } catch {}
  return "";
}
const CODEGRAPH_BIN = process.env.CODEGRAPH_BIN || resolveBin("codegraph");
const LERD_BIN = process.env.LERD_BIN || resolveBin("lerd");
const RUST_ANYTHING_BIN = process.env.RUST_ANYTHING_BIN || resolveBin("rust-anything");
const BRUNO_MCP_BIN = process.env.BRUNO_MCP_BIN || resolveNpx();

// web-search MCP: a local checkout. Default to <repo>/mcp-servers/web-search-mcp,
// falling back to ~/mcp-servers/web-search-mcp when the repo copy is absent (a
// machine that keeps the checkout outside the repo). Override via env.
const WEB_SEARCH_REPO = join(REPO, "mcp-servers", "web-search-mcp");
const WEB_SEARCH_MCP_DIR = process.env.WEB_SEARCH_MCP_DIR
  || (existsSync(WEB_SEARCH_REPO) ? WEB_SEARCH_REPO : join(HOME, "mcp-servers", "web-search-mcp"));
// compass MCP: the Compass browser (Windows) ships compass-mcp.exe next to
// compass.exe in %LOCALAPPDATA%\Compass\Application. From WSL it is reachable
// through the Windows mount and executed via WSLInterop — no bridge needed.
// The username segment is machine-specific, so resolve it by globbing
// /mnt/c/Users/*/AppData/Local/Compass/Application/compass-mcp.exe instead of
// hardcoding a user home. Empty means "no Compass on this machine": the
// template keeps enabled:true (the WSL case) and the renderer flips it to
// false below so the server does not fail to spawn on every start.
// Override via env. See docs/compass.md.
function resolveCompassBin() {
  if (process.env.COMPASS_MCP_BIN) return process.env.COMPASS_MCP_BIN;
  if (process.platform !== "linux") return "";
  const usersRoot = "/mnt/c/Users";
  try {
    for (const name of readdirSync(usersRoot)) {
      const candidate = join(usersRoot, name, "AppData", "Local", "Compass", "Application", "compass-mcp.exe");
      if (existsSync(candidate)) return candidate;
    }
  } catch {
    // /mnt/c not mounted (non-WSL Linux) — Compass is a Windows app
  }
  return "";
}
const COMPASS_MCP_BIN = resolveCompassBin();

// artcraft MCPs: FilmCraft (video editor), PdfCraft (PDF editor) and
// SoundCraft (DAW) ship a `<app>-cli.exe` helper with an `mcp` subcommand
// that serves MCP over stdio (headless engine by default; the `ui_*` tools
// need the desktop app in bridge/control mode instead). Install location
// depends on the installer: all-users under C:\Program Files\ArtCraft\<App>\,
// per-user under %LOCALAPPDATA%\Programs\ArtCraft\<App>\. From WSL both are
// reachable through the Windows mount and executed via WSLInterop — same
// pattern as Compass, no hardcoded username. Empty renders the server
// disabled. Overrides via env, one per app. See docs/artcraft.md.
function resolveCraftCliBin(appDir, exeName) {
  if (process.platform !== "linux") return "";
  const candidates = [join("/mnt/c/Program Files/ArtCraft", appDir, exeName)];
  try {
    for (const name of readdirSync("/mnt/c/Users")) {
      candidates.push(join("/mnt/c/Users", name, "AppData", "Local", "Programs", "ArtCraft", appDir, exeName));
    }
  } catch {
    // /mnt/c not mounted (non-WSL Linux) — ArtCraft apps are Windows apps
  }
  return candidates.find((c) => existsSync(c)) || "";
}
const FILMCRAFT_MCP_BIN = process.env.FILMCRAFT_MCP_BIN || resolveCraftCliBin("FilmCraft", "filmcraft-cli.exe");
const PDFCRAFT_MCP_BIN = process.env.PDFCRAFT_MCP_BIN || resolveCraftCliBin("PdfCraft", "pdfcraft-cli.exe");
const SOUNDCRAFT_MCP_BIN = process.env.SOUNDCRAFT_MCP_BIN || resolveCraftCliBin("SoundCraft", "soundcraft-cli.exe");

// argus MCP: Argus is a Windows task manager; argus.exe ships at
// C:\Program Files\Argus\argus.exe (or per-user under %LOCALAPPDATA%\Programs).
// `argus.exe --mcp` is a stdio bridge to the running Argus instance (read-only
// queries); from WSL it is reachable through /mnt/c and executed via
// WSLInterop. Empty renders the server disabled. Override via ARGUS_MCP_BIN.
// See docs/argus.md.
function resolveArgusBin() {
  if (process.env.ARGUS_MCP_BIN) return process.env.ARGUS_MCP_BIN;
  if (process.platform !== "linux") return "";
  const candidates = [join("/mnt/c/Program Files/Argus", "argus.exe")];
  try {
    for (const name of readdirSync("/mnt/c/Users")) {
      candidates.push(join("/mnt/c/Users", name, "AppData", "Local", "Programs", "Argus", "argus.exe"));
    }
  } catch {
    // /mnt/c not mounted (non-WSL Linux) — Argus is a Windows app
  }
  return candidates.find((c) => existsSync(c)) || "";
}
const ARGUS_MCP_BIN = resolveArgusBin();

// swiftdl MCP: SwiftDL is a Windows download manager installed per-user at
// %LOCALAPPDATA%\SwiftDL\swiftdl-app.exe (Program Files as fallback).
// `swiftdl-app.exe --mcp` is the stdio MCP server that queues downloads into
// the running SwiftDL app; from WSL it is reachable through /mnt/c and executed
// via WSLInterop. Empty renders the server disabled. Override via
// SWIFTDL_MCP_BIN. See docs/swiftdl.md.
function resolveSwiftdlBin() {
  if (process.env.SWIFTDL_MCP_BIN) return process.env.SWIFTDL_MCP_BIN;
  if (process.platform !== "linux") return "";
  const candidates = [join("/mnt/c/Program Files/SwiftDL", "swiftdl-app.exe")];
  try {
    for (const name of readdirSync("/mnt/c/Users")) {
      candidates.push(join("/mnt/c/Users", name, "AppData", "Local", "SwiftDL", "swiftdl-app.exe"));
    }
  } catch {
    // /mnt/c not mounted (non-WSL Linux) — SwiftDL is a Windows app
  }
  return candidates.find((c) => existsSync(c)) || "";
}
const SWIFTDL_MCP_BIN = resolveSwiftdlBin();
const SWIFTDL_MCP_SCRIPT = join(REPO, "scripts", "swiftdl-mcp.mjs");

// ---- Which config dir? ----------------------------------------------------
// Windows: %USERPROFILE%\.config\opencode  (same logical location as Linux ~/.config/opencode)
const CONFIG_DIR = process.env.OPENCODE_CONFIG_DIR
  || join(HOME, ".config", "opencode");

// ---- Render ---------------------------------------------------------------
const template = readFileSync(join(REPO, "config", "opencode.json.template"), "utf8");

// Token values become JSON string contents: escape backslashes (Windows paths
// use `\`, which must be `\\` inside a JSON string) so the output stays valid
// on native Windows. Forward-slash Linux paths are unaffected.
const escapeJsonPath = (p) => p.replaceAll("\\", "\\\\");

const rendered0 = template
  .replaceAll("{{OPEN_DESIGN_DIR}}", escapeJsonPath(OPEN_DESIGN_DIR))
  .replaceAll("{{NODE_BIN}}", escapeJsonPath(NODE_BIN))
  .replaceAll("{{REA_MCP_BIN}}", escapeJsonPath(REA_MCP_BIN))
  .replaceAll("{{AGENTS_SKILLS}}", escapeJsonPath(AGENTS_SKILLS))
  .replaceAll("{{HEADROOM_BIN}}", escapeJsonPath(HEADROOM_BIN))
  .replaceAll("{{OBSCURA_BIN}}", escapeJsonPath(OBSCURA_BIN))
  .replaceAll("{{REA_GHIDRA_DIR}}", escapeJsonPath(REA_GHIDRA_DIR))
  .replaceAll("{{REA_JAVA_HOME}}", escapeJsonPath(REA_JAVA_HOME))
  .replaceAll("{{WEB_SEARCH_MCP_DIR}}", escapeJsonPath(WEB_SEARCH_MCP_DIR))
  .replaceAll("{{COMPASS_MCP_BIN}}", escapeJsonPath(COMPASS_MCP_BIN))
  .replaceAll("{{FILMCRAFT_MCP_BIN}}", escapeJsonPath(FILMCRAFT_MCP_BIN))
  .replaceAll("{{PDFCRAFT_MCP_BIN}}", escapeJsonPath(PDFCRAFT_MCP_BIN))
  .replaceAll("{{SOUNDCRAFT_MCP_BIN}}", escapeJsonPath(SOUNDCRAFT_MCP_BIN))
  .replaceAll("{{ARGUS_MCP_BIN}}", escapeJsonPath(ARGUS_MCP_BIN))
  .replaceAll("{{SWIFTDL_MCP_BIN}}", escapeJsonPath(SWIFTDL_MCP_BIN))
  .replaceAll("{{SWIFTDL_MCP_SCRIPT}}", escapeJsonPath(SWIFTDL_MCP_SCRIPT))
  .replaceAll("{{CODEGRAPH_BIN}}", escapeJsonPath(CODEGRAPH_BIN))
  .replaceAll("{{LERD_BIN}}", escapeJsonPath(LERD_BIN))
  .replaceAll("{{RUST_ANYTHING_BIN}}", escapeJsonPath(RUST_ANYTHING_BIN))
  .replaceAll("{{BRUNO_MCP_BIN}}", escapeJsonPath(BRUNO_MCP_BIN));
// No binary / Windows app resolved: disable server instead of spawning invalid command (prevents failed status).
function disableIfEmpty(rendered, key) {
  let out = rendered.replace(new RegExp(`("${key}": \\{[\\s\\S]*?"enabled":) true`), "$1 false");
  // Fix ["", "mcp"] -> ["key", "mcp"] to avoid ChildProcess.spawn("") => Unknown: ChildProcess.spawn ( mcp)
  const marker = '"' + key + '": {';
  const idx = out.indexOf(marker);
  if (idx !== -1) {
    const cmdIdx = out.indexOf('"command": [', idx);
    if (cmdIdx !== -1 && cmdIdx - idx < 600) {
      const endIdx = out.indexOf(']', cmdIdx);
      if (endIdx !== -1) {
        const cmdBlock = out.slice(cmdIdx, endIdx + 1);
        if (cmdBlock.includes('""')) {
          const fixed = cmdBlock.replace('""', '"' + key + '"');
          out = out.slice(0, cmdIdx) + fixed + out.slice(endIdx + 1);
        }
      }
    }
  }
  return out;
}
function enableIfExists(rendered, key) {
  return rendered.replace(new RegExp(`("${key}": \\{[\\s\\S]*?"enabled":) false`), "$1 true");
}
let _r = rendered0;
// Disable when binary/dist missing, enable when present (rust-anything defaults disabled in template)
if (!COMPASS_MCP_BIN) _r = disableIfEmpty(_r, "compass");
if (!FILMCRAFT_MCP_BIN) _r = disableIfEmpty(_r, "filmcraft");
if (!PDFCRAFT_MCP_BIN) _r = disableIfEmpty(_r, "pdfcraft");
if (!SOUNDCRAFT_MCP_BIN) _r = disableIfEmpty(_r, "soundcraft");
if (!ARGUS_MCP_BIN) _r = disableIfEmpty(_r, "argus");
if (!SWIFTDL_MCP_BIN) _r = disableIfEmpty(_r, "swiftdl");

if (!CODEGRAPH_BIN) _r = disableIfEmpty(_r, "codegraph");
else _r = enableIfExists(_r, "codegraph");

if (!LERD_BIN) _r = disableIfEmpty(_r, "lerd");
else _r = enableIfExists(_r, "lerd");

if (!RUST_ANYTHING_BIN) _r = disableIfEmpty(_r, "rust-anything");
else _r = enableIfExists(_r, "rust-anything");

if (!BRUNO_MCP_BIN) _r = disableIfEmpty(_r, "bruno");
else _r = enableIfExists(_r, "bruno");

if (!existsSync(join(WEB_SEARCH_MCP_DIR, "dist", "index.js"))) _r = disableIfEmpty(_r, "web-search");
else _r = enableIfExists(_r, "web-search");

let rendered = _r;

// Validate final JSON is well-formed (template is JSON with {{}} tokens only)
let _parsed;
try {
  _parsed = JSON.parse(rendered);
} catch (e) {
  throw e;
}
// Fixup REA 7.2: empty GHIDRA_INSTALL_DIR / JAVA_HOME ("") is invalid — must be absolute or omitted.
// If both not set, REA works without Ghidra (core tools still work). So drop empty keys.
if (_parsed?.mcp?.rea?.environment) {
  const env = _parsed.mcp.rea.environment;
  // Remove empty string entries
  for (const k of Object.keys(env)) {
    const v = env[k];
    if (v === "" || v == null) {
      delete env[k];
    }
  }
  // If no env keys left, remove environment object entirely
  if (Object.keys(env).length === 0) {
    delete _parsed.mcp.rea.environment;
  }
  // Re-serialize with fixup
  rendered = JSON.stringify(_parsed, null, 2);
}
JSON.parse(rendered);

mkdirSync(CONFIG_DIR, { recursive: true });
const out = join(CONFIG_DIR, "opencode.json");
writeFileSync(out, rendered);

console.log(`Rendered config -> ${out}`);
console.log(`  OPEN_DESIGN_DIR = ${OPEN_DESIGN_DIR}`);
console.log(`  NODE_BIN        = ${NODE_BIN}`);
console.log(`  REA_MCP_BIN     = ${REA_MCP_BIN}`);
console.log(`  AGENTS_SKILLS   = ${AGENTS_SKILLS}`);
console.log(`  HEADROOM_BIN    = ${HEADROOM_BIN}`);
console.log(`  OBSCURA_BIN     = ${OBSCURA_BIN}`);
console.log(`  REA_GHIDRA_DIR  = ${REA_GHIDRA_DIR || "(unset — rea Ghidra tools disabled)"}`);
console.log(`  REA_JAVA_HOME   = ${REA_JAVA_HOME || "(unset)"}`);
console.log(`  WEB_SEARCH_DIR  = ${WEB_SEARCH_MCP_DIR}`);
console.log(`  COMPASS_MCP_BIN = ${COMPASS_MCP_BIN || "(unset — compass MCP disabled)"}`);
console.log(`  FILMCRAFT_BIN   = ${FILMCRAFT_MCP_BIN || "(unset — filmcraft MCP disabled)"}`);
console.log(`  PDFCRAFT_BIN    = ${PDFCRAFT_MCP_BIN || "(unset — pdfcraft MCP disabled)"}`);
console.log(`  SOUNDCRAFT_BIN  = ${SOUNDCRAFT_MCP_BIN || "(unset — soundcraft MCP disabled)"}`);
console.log(`  ARGUS_MCP_BIN   = ${ARGUS_MCP_BIN || "(unset — argus MCP disabled)"}`);
console.log(`  SWIFTDL_MCP_BIN = ${SWIFTDL_MCP_BIN || "(unset — swiftdl MCP disabled)"}`);
console.log(`  OPENCODE_CONFIG = ${out}`);
if (!existsSync(OPEN_DESIGN_DIR)) {
  console.warn(`WARN: OPEN_DESIGN_DIR does not exist: ${OPEN_DESIGN_DIR}`);
}
if (!existsSync(REA_MCP_BIN)) {
  console.warn(`WARN: rea MCP wrapper not installed: ${REA_MCP_BIN} — run shell/setup-zsh.sh or copy shell/bin/rea-mcp`);
}
if (!existsSync(join(WEB_SEARCH_MCP_DIR, "dist", "index.js"))) {
  console.warn(`WARN: web-search MCP not built: ${join(WEB_SEARCH_MCP_DIR, "dist", "index.js")}`);
}
if (COMPASS_MCP_BIN && !existsSync(COMPASS_MCP_BIN)) {
  console.warn(`WARN: compass MCP binary not found: ${COMPASS_MCP_BIN} — install Compass on Windows (see docs/compass.md)`);
}
if (FILMCRAFT_MCP_BIN && !existsSync(FILMCRAFT_MCP_BIN)) {
  console.warn(`WARN: filmcraft MCP binary not found: ${FILMCRAFT_MCP_BIN} — install FilmCraft on Windows (see docs/artcraft.md)`);
}
if (PDFCRAFT_MCP_BIN && !existsSync(PDFCRAFT_MCP_BIN)) {
  console.warn(`WARN: pdfcraft MCP binary not found: ${PDFCRAFT_MCP_BIN} — install PdfCraft on Windows (see docs/artcraft.md)`);
}
if (SOUNDCRAFT_MCP_BIN && !existsSync(SOUNDCRAFT_MCP_BIN)) {
  console.warn(`WARN: soundcraft MCP binary not found: ${SOUNDCRAFT_MCP_BIN} — install SoundCraft on Windows (see docs/artcraft.md)`);
}
if (ARGUS_MCP_BIN && !existsSync(ARGUS_MCP_BIN)) {
  console.warn(`WARN: argus MCP binary not found: ${ARGUS_MCP_BIN} — install Argus on Windows (see docs/argus.md)`);
}
if (SWIFTDL_MCP_BIN && !existsSync(SWIFTDL_MCP_BIN)) {
  console.warn(`WARN: swiftdl MCP binary not found: ${SWIFTDL_MCP_BIN} — install SwiftDL on Windows (see docs/swiftdl.md)`);
}
if (REA_GHIDRA_DIR && !existsSync(REA_GHIDRA_DIR)) {
  console.warn(`WARN: REA_GHIDRA_DIR does not exist: ${REA_GHIDRA_DIR}`);
}
if (!existsSync(OBSCURA_BIN) && OBSCURA_BIN !== "obscura") {
  console.warn(`WARN: obscura binary not found: ${OBSCURA_BIN}`);
}
if (OBSCURA_BIN === "obscura") {
  // Bare name: resolve it through the OS so a fresh machine still renders, and
  // only warn when nothing answers. `where` on Windows, `command -v` elsewhere —
  // setup-windows.ps1 runs this same renderer, which has no POSIX shell.
  try {
    if (process.platform === "win32") {
      execFileSync("where", ["obscura"], { stdio: "ignore" });
    } else {
      execFileSync("sh", ["-c", "command -v obscura"], { stdio: "ignore" });
    }
  } catch {
    console.warn("WARN: `obscura` not on PATH — the obscura MCP server will fail to start (see docs/obscura.md)");
  }
}
