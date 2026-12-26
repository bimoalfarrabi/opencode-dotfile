#!/usr/bin/env node
// SwiftDL MCP server for WSL -> Windows SwiftDL.
//
// SwiftDL ships `swiftdl-app.exe --mcp`, but its v0.6.8 stdio bridge parses the
// local API response body raw (split on the header terminator, then JSON.parse).
// tiny-http switches to `Transfer-Encoding: chunked` once the body grows (e.g.
// `aria2.tellStopped` with a few dozen finished downloads), so the bridge's
// parse fails and every list_downloads (all/finished) ends as "Couldn't reach
// SwiftDL" after 30 retries. This wrapper speaks the same MCP protocol and
// tools, and talks to the same local API through Node's HTTP client, which
// decodes chunked responses properly.
//
// Settings and executable are the same ones SwiftDL uses:
//   %APPDATA%\com.swiftdl.app\settings.json  -> /mnt/c/Users/*/AppData/Roaming/...
//   %LOCALAPPDATA%\SwiftDL\swiftdl-app.exe   -> /mnt/c/Users/*/AppData/Local/...
// Override with SWIFTDL_EXE / SWIFTDL_SETTINGS.

import { createInterface } from "node:readline";
import { request } from "node:http";
import { readFileSync, readdirSync, existsSync } from "node:fs";
import { join } from "node:path";
import { spawn } from "node:child_process";

const VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"];

function userDirs() {
  try {
    return readdirSync("/mnt/c/Users").map((name) => join("/mnt/c/Users", name));
  } catch {
    return [];
  }
}

function findExe() {
  if (process.env.SWIFTDL_EXE) return process.env.SWIFTDL_EXE;
  for (const user of userDirs()) {
    const candidate = join(user, "AppData", "Local", "SwiftDL", "swiftdl-app.exe");
    if (existsSync(candidate)) return candidate;
  }
  return "";
}

function findSettings() {
  if (process.env.SWIFTDL_SETTINGS) return process.env.SWIFTDL_SETTINGS;
  for (const user of userDirs()) {
    const candidate = join(user, "AppData", "Roaming", "com.swiftdl.app", "settings.json");
    if (existsSync(candidate)) return candidate;
  }
  return "";
}

function readSettings() {
  const path = findSettings();
  try {
    const raw = readFileSync(path);
    return JSON.parse(raw.toString("utf8"));
  } catch {
    return {};
  }
}

function apiFromSettings() {
  const s = readSettings();
  if (!s.apiEnabled || !s.apiSecret) {
    throw new Error("SwiftDL's connection for AI assistants is off. In SwiftDL, open Settings → Browser → AI assistants and choose Set up.");
  }
  return { port: Number(s.apiPort) || 6800, secret: String(s.apiSecret) };
}

function post(port, body) {
  return new Promise((resolve) => {
    const req = request(
      {
        host: "127.0.0.1",
        port,
        path: "/jsonrpc",
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Content-Length": Buffer.byteLength(body),
          Connection: "close",
        },
        timeout: 20000,
      },
      (res) => {
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          try {
            resolve(JSON.parse(Buffer.concat(chunks).toString("utf8")));
          } catch {
            resolve(null);
          }
        });
        res.on("error", () => resolve(null));
      },
    );
    req.on("timeout", () => { req.destroy(); resolve(null); });
    req.on("error", () => resolve(null));
    req.write(body);
    req.end();
  });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function call(method, params) {
  const api = apiFromSettings();
  const body = JSON.stringify({ id: 1, jsonrpc: "2.0", method, params: [`token:${api.secret}`, ...params] });
  let answer = await post(api.port, body);
  if (!answer) {
    const exe = findExe();
    if (exe) {
      try {
        const child = spawn(exe, ["--background"], { detached: true, stdio: "ignore" });
        child.unref();
      } catch {}
    }
    for (let i = 0; i < 30 && !answer; i++) {
      await sleep(500);
      answer = await post(api.port, body);
    }
  }
  if (!answer) {
    throw new Error("Couldn't reach SwiftDL. Is it installed, and was it restarted after turning on AI assistants?");
  }
  if (answer.error) {
    throw new Error(answer.error.message || "SwiftDL said no");
  }
  return answer.result;
}

function size(n) {
  const units = ["B", "KB", "MB", "GB", "TB"];
  let v = Number(n);
  let i = 0;
  while (v >= 1024 && i < units.length - 1) { v /= 1024; i++; }
  return i === 0 ? `${n} B` : `${v.toFixed(1)} ${units[i]}`;
}

function describe(d) {
  const num = (k) => {
    const n = Number.parseInt(d[k], 10);
    return Number.isFinite(n) ? n : 0;
  };
  const total = num("totalLength");
  const done = num("completedLength");
  const speed = num("downloadSpeed");
  const path = d?.files?.[0]?.path ?? "";
  const name = path.split(/[\\/]/).pop() || path;
  const status = d.status === "active" ? "downloading" : d.status === "waiting" ? "queued" : d.status === "complete" ? "finished" : (d.status ?? "");
  let line = `[${d.gid ?? ""}] ${name}: ${status}`;
  if (total > 0 && status !== "finished") {
    line += `, ${Math.floor((done * 100) / total)}% of ${size(total)}`;
  } else if (total > 0) {
    line += `, ${size(total)}`;
  }
  if (speed > 0) line += `, ${size(speed)}/s`;
  if (typeof d.errorMessage === "string" && d.errorMessage) line += `, error: ${d.errorMessage}`;
  return line + ` (${path})`;
}

function tools() {
  const id = { type: "string", description: "The download's id, from list_downloads" };
  return [
    {
      name: "add_download",
      title: "Download a link",
      description: "Downloads a link on the user's computer with SwiftDL: a file (zip, iso, pdf, installer...), a video or playlist page (YouTube and most video sites), or a magnet link. It starts at once and is saved in the user's download folder, sorted by type.",
      inputSchema: {
        type: "object",
        properties: {
          url: { type: "string", description: "The link (http, https, ftp or magnet)" },
          quality: { type: "string", enum: ["high", "best", "audio"], description: "For videos: high (up to 1080p, the default), best, or audio (sound only)" },
        },
        required: ["url"],
      },
    },
    {
      name: "list_downloads",
      title: "List downloads",
      description: "Lists SwiftDL's downloads with their id, status, progress, speed, size and where they're saved.",
      inputSchema: {
        type: "object",
        properties: {
          status: { type: "string", enum: ["all", "active", "waiting", "finished"], description: "Which to list: active (downloading), waiting (queued or paused), finished (done or failed), or all (the default)" },
        },
      },
      annotations: { readOnlyHint: true },
    },
    { name: "pause_download", title: "Pause a download", description: "Pauses a download. It can be resumed later from where it stopped.", inputSchema: { type: "object", properties: { id }, required: ["id"] } },
    { name: "resume_download", title: "Resume a download", description: "Resumes a paused download, or retries a failed one.", inputSchema: { type: "object", properties: { id }, required: ["id"] } },
    { name: "remove_download", title: "Remove a download", description: "Cancels a download and removes it from SwiftDL's list. A finished file stays on disk.", inputSchema: { type: "object", properties: { id }, required: ["id"] }, annotations: { destructiveHint: true } },
    { name: "pause_all", title: "Pause everything", description: "Pauses all running downloads.", inputSchema: { type: "object", properties: {} } },
    { name: "resume_all", title: "Resume everything", description: "Resumes all paused downloads.", inputSchema: { type: "object", properties: {} } },
  ];
}

function argId(args) {
  if (typeof args?.id === "string" && args.id.length > 0) return args.id;
  throw new Error("Give the download's id (from list_downloads).");
}

async function callTool(name, args) {
  const a = args ?? {};
  switch (name) {
    case "add_download": {
      const url = typeof a.url === "string" ? a.url : null;
      if (!url) throw new Error("Give a url to download.");
      const quality = typeof a.quality === "string" ? a.quality : "high";
      await call("swiftdl.add", [url, { quality }]);
      return `Started downloading ${url} in SwiftDL. Use list_downloads to see its progress.`;
    }
    case "list_downloads": {
      const which = typeof a.status === "string" ? a.status : "all";
      const rows = [];
      if (["all", "active"].includes(which)) rows.push(...asList(await call("aria2.tellActive", [])));
      if (["all", "waiting"].includes(which)) rows.push(...asList(await call("aria2.tellWaiting", [0, 1000])));
      if (["all", "finished"].includes(which)) rows.push(...asList(await call("aria2.tellStopped", [0, 1000])));
      if (rows.length === 0) return "No downloads.";
      return rows.map(describe).join("\n");
    }
    case "pause_download":
      await call("aria2.pause", [argId(a)]);
      return "Paused.";
    case "resume_download":
      await call("aria2.unpause", [argId(a)]);
      return "Resumed.";
    case "remove_download":
      await call("aria2.remove", [argId(a)]);
      return "Removed from SwiftDL.";
    case "pause_all":
      await call("aria2.pauseAll", []);
      return "Paused all downloads.";
    case "resume_all":
      await call("aria2.unpauseAll", []);
      return "Resumed all downloads.";
    default:
      throw new Error(`Unknown tool ${name}`);
  }
}

const asList = (v) => (Array.isArray(v) ? v : []);

async function handle(msg) {
  const id = msg.id;
  const method = typeof msg.method === "string" ? msg.method : "";
  const ok = (result) => ({ jsonrpc: "2.0", id, result });
  if (method === "initialize") {
    const asked = msg.params?.protocolVersion ?? "";
    const version = VERSIONS.includes(asked) ? asked : VERSIONS[0];
    return ok({
      protocolVersion: version,
      capabilities: { tools: {} },
      serverInfo: { name: "swiftdl", title: "SwiftDL", version: "0.6.8-node-bridge" },
      instructions: "SwiftDL is the user's download manager. Use add_download to download a file or a video (YouTube and most video sites) to their computer, and list_downloads to see progress. Downloads run in SwiftDL, so they continue after this conversation.",
    });
  }
  if (method === "ping") return ok({});
  if (method === "tools/list") return ok({ tools: tools() });
  if (method === "tools/call") {
    const name = typeof msg.params?.name === "string" ? msg.params.name : "";
    const args = msg.params?.arguments ?? {};
    try {
      const text = await callTool(name, args);
      return ok({ content: [{ type: "text", text }], isError: false });
    } catch (e) {
      return ok({ content: [{ type: "text", text: String(e?.message ?? e) }], isError: true });
    }
  }
  return { jsonrpc: "2.0", id, error: { code: -32601, message: `Unknown method ${method}` } };
}

const rl = createInterface({ input: process.stdin, crlfDelay: Infinity });
for await (const line of rl) {
  if (!line.trim()) continue;
  let msg;
  try {
    msg = JSON.parse(line);
  } catch {
    process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }) + "\n");
    continue;
  }
  if (msg.id === undefined || msg.id === null) continue; // notification
  const reply = await handle(msg);
  process.stdout.write(JSON.stringify(reply) + "\n");
}
