#!/usr/bin/env node
/**
 * oc-usage — OpenCode spend/token summary for several windows at once.
 *
 * Uses `opencode stats --json`, so it follows the same numbers the CLI reports.
 *
 * USAGE
 *   oc-usage                 today, 3 days, 7 days, 30 days, lifetime
 *   oc-usage --days 14       one window
 *   oc-usage models 7        per-model breakdown for the last 7 days
 *   oc-usage --json          machine-readable window summary
 */
import { execFile } from "node:child_process";
import { promisify } from "node:util";

const run = promisify(execFile);

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function statsJson(args, attempt = 0) {
  try {
    const { stdout } = await run("opencode", ["stats", ...args, "--json"], { maxBuffer: 32 * 1024 * 1024 });
    return JSON.parse(stdout);
  } catch (err) {
    // Service opencode bisa sedang restart (CLI-nya membalas 503 / ECONNRESET
    // sementara ia respawn `serve --service`). Retry sampai service siap.
    if (attempt < 4) {
      await sleep(1000 * (attempt + 1));
      return statsJson(args, attempt + 1);
    }
    throw err;
  }
}
const argv = process.argv.slice(2);
const has = (f) => argv.includes(f);
const val = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 && argv[i + 1] && !argv[i + 1].startsWith("--") ? argv[i + 1] : d;
};

const WINDOWS = [
  { id: "today", label: "Today", args: ["--days", "0"] },
  { id: "3d", label: "3 days", args: ["--days", "3"] },
  { id: "7d", label: "7 days", args: ["--days", "7"] },
  { id: "30d", label: "30 days", args: ["--days", "30"] },
  { id: "all", label: "Lifetime", args: ["--all"] },
];

function tokens(n) {
  if (!Number.isFinite(n)) return "-";
  const abs = Math.abs(n);
  if (abs >= 1e9) return `${(n / 1e9).toFixed(1)}b`;
  if (abs >= 1e6) return `${(n / 1e6).toFixed(1)}m`;
  if (abs >= 1e3) return `${(n / 1e3).toFixed(1)}k`;
  return String(Math.round(n));
}

function money(n) {
  if (!Number.isFinite(n)) return "-";
  return `$${n < 1 ? n.toFixed(4) : n.toFixed(2)}`;
}

function pct(n) {
  if (!Number.isFinite(n)) return "-";
  return `${n.toFixed(1)}%`;
}

function summarize(id, label, raw) {
  const t = raw.tokens || {};
  const cache = t.cache || {};
  const input = t.input || 0;
  const cacheRead = cache.read || 0;
  return {
    id,
    label,
    cost: raw.cost || 0,
    input,
    output: t.output || 0,
    reasoning: t.reasoning || 0,
    cacheRead,
    cacheWrite: cache.write || 0,
    cachedPct: input + cacheRead > 0 ? (cacheRead / (input + cacheRead)) * 100 : 0,
    sessions: raw.sessions || 0,
    prompts: raw.prompts || 0,
    steps: raw.steps || 0,
  };
}

function table(rows) {
  const head = ["Window", "Cost", "Input", "Output", "Cache read", "Cached", "Sessions"];
  const body = rows.map((r) => [
    r.label,
    money(r.cost),
    tokens(r.input),
    tokens(r.output),
    tokens(r.cacheRead),
    pct(r.cachedPct),
    String(r.sessions),
  ]);
  const widths = head.map((h, i) => Math.max(h.length, ...body.map((row) => row[i].length)));
  const line = (cells) => cells.map((c, i) => (i === 0 ? c.padEnd(widths[i]) : c.padStart(widths[i]))).join("  ");
  return [line(head), line(widths.map((w) => "─".repeat(w))), ...body.map(line)].join("\n");
}

async function windows() {
  const results = await Promise.all(
    WINDOWS.map((w) =>
      statsJson(w.args).then((raw) => summarize(w.id, w.label, raw)).catch((err) => ({ id: w.id, label: w.label, error: err.message })),
    ),
  );
  return results;
}

async function models(days) {
  const raw = await statsJson(["--days", String(days), "--models"]);
  const list = Array.isArray(raw.models) ? raw.models : [];
  const rows = list
    .map((m) => ({
      model: m.model,
      cost: m.cost || 0,
      steps: m.steps || 0,
      input: m.tokens?.input || 0,
      output: m.tokens?.output || 0,
      cacheRead: m.tokens?.cache?.read || 0,
    }))
    .sort((a, b) => b.cost - a.cost);
  const head = ["Model", "Provider", "Cost", "Steps", "Input", "Output", "Cache read"];
  const body = rows.map((r) => [
    r.model.id,
    r.model.providerID,
    money(r.cost),
    String(r.steps),
    tokens(r.input),
    tokens(r.output),
    tokens(r.cacheRead),
  ]);
  const widths = head.map((h, i) => Math.max(h.length, ...body.map((row) => row[i].length)));
  const line = (cells) => cells.map((c, i) => (i === 0 ? c.padEnd(widths[i]) : c.padStart(widths[i]))).join("  ");
  return [`Last ${days} days · by model`, "", line(head), line(widths.map((w) => "─".repeat(w))), ...body.map(line)].join("\n");
}

async function main() {
  if (has("--help") || has("-h")) {
    console.log("Usage: oc-usage [--days N | models [N] | --json]");
    return;
  }
  if (has("--json")) {
    const rows = await windows();
    console.log(JSON.stringify(rows, null, 2));
    return;
  }
  if (argv[0] === "models") {
    const days = Number(val("models", "7")) || 7;
    console.log(await models(days));
    return;
  }
  if (has("--days")) {
    const days = Number(val("--days", "0"));
    const label = days === 0 ? "Today" : `Last ${days} days`;
    const raw = await statsJson(["--days", String(days)]);
    const row = summarize(`d${days}`, label, raw);
    console.log(table([row]));
    return;
  }
  const rows = await windows();
  if (rows.some((r) => r.error)) {
    for (const r of rows) if (r.error) console.error(`${r.label}: ${r.error}`);
  }
  console.log("OpenCode usage · all projects\n");
  console.log(table(rows.filter((r) => !r.error)));
}

main().catch((err) => {
  console.error(`oc-usage: ${err.message}`);
  process.exit(1);
});
