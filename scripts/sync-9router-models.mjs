#!/usr/bin/env node
/**
 * HISTORICAL — 9router was removed in Dec 2026. Use sync-direct-models.mjs.
 *
 * sync-9router-models.mjs — reconcile 9router model prefixes in OpenCode v2 config
 *
 * Adds the models the gateway's /v1/models reports that the config is missing,
 * for the requested prefixes (default: kenari/, octa-labs/), and mirrors the
 * resulting model block into the dotfile template so `render-config.mjs` does
 * not wipe it.
 *
 * Media-generation models (image / video / TTS / ASR / music) are skipped by
 * default, matching what the config already carries; --include-media adds them.
 *
 * Metadata rules (mirrors how the live config was built):
 *   limit.context / limit.output  <- gateway capabilities (authoritative)
 *   capabilities.input            <- ["text"] + "image" when the gateway reports vision
 *   capabilities.output           <- ["text"]
 *   capabilities.tools            <- gateway tools flag
 *   capabilities.reasoning        <- gateway reasoning flag; effort ladder from
 *                                    models.dev when it has the model, else the
 *                                    gateway's effort-supported ladder, else omitted
 *
 * Existing entries are never rewritten. Stale entries (config has, gateway does
 * not) are reported, and only removed with --prune.
 *
 * USAGE
 *   node scripts/sync-9router-models.mjs                     # dry run
 *   node scripts/sync-9router-models.mjs --write             # write live config
 *   node scripts/sync-9router-models.mjs --write --template   # + mirror into config/opencode.json.template
 *   node scripts/sync-9router-models.mjs --prefixes kenari/,octa-labs/ --prune --write
 *   node scripts/sync-9router-models.mjs --include-media --write
 *   node scripts/sync-9router-models.mjs --config /path/opencode.json --template /path/opencode.json.template
 *
 * The gateway URL and key come from providers["9router"].settings in the config
 * ({env:VAR} and {file:PATH} placeholders are resolved). The script is
 * idempotent; a timestamped backup is written next to the live config first.
 */
import { readFileSync, writeFileSync, copyFileSync, existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const argv = process.argv.slice(2);
const has = (f) => argv.includes(f);
const val = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 && argv[i + 1] && !argv[i + 1].startsWith("--") ? argv[i + 1] : d;
};

const WRITE = has("--write");
const PRUNE = has("--prune");
const INCLUDE_MEDIA = has("--include-media");
const PREFIXES = val("--prefixes", "kenari/,octa-labs/").split(",").map((s) => s.trim()).filter(Boolean);
const HOME = process.env.HOME || process.env.USERPROFILE;
const CONFIG = val("--config", join(process.env.OPENCODE_CONFIG_DIR || join(HOME, ".config", "opencode"), "opencode.json"));
const DEFAULT_TEMPLATE = join(dirname(fileURLToPath(import.meta.url)), "..", "config", "opencode.json.template");
const TEMPLATE = has("--template") ? val("--template", DEFAULT_TEMPLATE) : null;
const DEFAULT_LADDER = ["low", "medium", "high", "max"];

const MEDIA_RE = [
  /(^|-)(gpt-image|imagine-image|hunyuan-image|qwen-image|agnes-image|muse-image|image-art|nano-banana)/,
  /(^|-)(veo|seedance|kling|muse-video|video-art)(-|:|$)/,
  /(^|-)(tts|whisper|transcribe|lyria|speech|music)(-|:|$)/,
];
const isMedia = (bare) => MEDIA_RE.some((re) => re.test(bare.toLowerCase()));
const norm = (s) => s.toLowerCase().replace(/[:@].*$/, "").replace(/[._]/g, "-");

// ---- load config ----------------------------------------------------------
if (!existsSync(CONFIG)) {
  console.error(`ERROR: config not found: ${CONFIG}`);
  process.exit(1);
}
const cfg = JSON.parse(readFileSync(CONFIG, "utf8"));
const provider = cfg?.providers?.["9router"];
if (!provider?.models) {
  console.error(`ERROR: providers.9router.models missing in ${CONFIG}`);
  process.exit(1);
}
const { baseURL, apiKey } = provider.settings ?? {};
if (!baseURL) {
  console.error("ERROR: providers.9router.settings.baseURL is missing");
  process.exit(1);
}

function resolveSecret(v) {
  if (typeof v !== "string") return v;
  const env = v.match(/^\{env:([^}]+)\}$/);
  if (env) return process.env[env[1]] ?? "";
  const file = v.match(/^\{file:(.+)\}$/);
  if (file) return readFileSync(file[1], "utf8").trim();
  return v;
}

// ---- gateway --------------------------------------------------------------
const base = baseURL.replace(/\/+$/, "");
const res = await fetch(base + "/models", {
  headers: apiKey ? { Authorization: `Bearer ${resolveSecret(apiKey)}` } : {},
});
if (!res.ok) {
  console.error(`ERROR: ${base}/models -> HTTP ${res.status}`);
  process.exit(1);
}
const listed = (await res.json()).data ?? [];
const gateway = new Map(listed.map((m) => [m.id, m.capabilities ?? {}]));
console.log(`gateway: ${base} · ${gateway.size} models · ${listed.length} raw entries`);

// ---- models.dev metadata (best effort) ------------------------------------
let md = null;
try {
  const mdRes = await fetch("https://models.dev/api.json");
  if (mdRes.ok) md = await mdRes.json();
} catch {
  console.warn("WARN: models.dev unreachable; ladders fall back to the generic one.");
}
const PREFER = ["openai", "anthropic", "google", "x-ai", "zhipuai", "moonshotai", "deepseek", "alibaba", "minimax", "meta"];
const mdIndex = new Map();
if (md) {
  for (const [p, prov] of Object.entries(md)) {
    for (const [id, model] of Object.entries(prov.models ?? {})) {
      const n = norm(id);
      if (!mdIndex.has(n)) mdIndex.set(n, []);
      mdIndex.get(n).push({ p, model });
    }
  }
}
const mdEffort = (model) => (model?.reasoning_options ?? []).find((o) => o.type === "effort")?.values;

// ---- plan -----------------------------------------------------------------
const models = provider.models;
const existing = new Set(Object.keys(models));
const additions = [];
const stale = [];
const skippedMedia = [];

for (const prefix of PREFIXES) {
  for (const [id, caps] of gateway) {
    if (!id.startsWith(prefix)) continue;
    if (existing.has(id)) continue;
    const bare = id.slice(prefix.length);
    if (!INCLUDE_MEDIA && isMedia(bare)) {
      skippedMedia.push(id);
      continue;
    }

    let mdModel = null;
    if (md) {
      if (prefix === "kenari/") mdModel = md.kenari?.models?.[bare] ?? null;
      if (!mdModel) {
        const cands = mdIndex.get(norm(bare)) ?? [];
        const preferred = PREFER.map((p) => cands.find((c) => c.p === p)).find(Boolean);
        mdModel = (preferred ?? cands[0])?.model ?? null;
      }
    }

    const context = caps.contextWindow ?? mdModel?.limit?.context;
    const output = caps.maxOutput ?? mdModel?.limit?.output;
    const reasoning = caps.reasoning === true;
    const effort = reasoning ? mdEffort(mdModel) : undefined;
    const entry = {
      capabilities: {
        input: caps.vision ? ["text", "image"] : ["text"],
        output: ["text"],
        reasoning: reasoning
          ? {
              ...(effort?.length ? { effort } : caps.thinkingEffortSupported ? { effort: DEFAULT_LADDER } : {}),
              supported: true,
              ...(typeof caps.thinkingCanDisable === "boolean" ? { toggle: caps.thinkingCanDisable } : {}),
            }
          : { supported: false },
        tools: caps.tools !== false,
      },
      ...(context && output ? { limit: { context, output } } : {}),
      name: id,
    };
    additions.push({ id, entry, mdSource: mdModel ? "models.dev" : "gateway-only" });
  }

  for (const id of existing) {
    if (id.startsWith(prefix) && !gateway.has(id)) stale.push(id);
  }
}

console.log(`\nadd: ${additions.length} · skip media: ${skippedMedia.length} · stale: ${stale.length}`);
for (const { id, entry, mdSource } of additions) {
  const r = entry.capabilities.reasoning;
  console.log(`  + ${id}  ctx=${entry.limit?.context ?? "?"} out=${entry.limit?.output ?? "?"} reason=${r.supported ? (r.effort ?? "toggle-only").toString() : "no"} [${mdSource}]`);
}
if (skippedMedia.length) console.log(`\nskipped media: ${skippedMedia.join(", ")}`);
if (stale.length) console.log(`\nstale (config-only): ${stale.join(", ")}`);

// ---- merge, preserving the config's grouped+sorted key order ---------------
const allKeys = [...existing, ...additions.map((a) => a.id)];
if (PRUNE) for (const id of stale) allKeys.splice(allKeys.indexOf(id), 1);
const groups = new Map();
for (const k of allKeys) {
  const g = k.includes("/") ? k.split("/")[0] : "(none)";
  if (!groups.has(g)) groups.set(g, []);
  groups.get(g).push(k);
}
const ordered = {};
for (const arr of groups.values()) for (const k of arr.sort()) ordered[k] = models[k] ?? additions.find((a) => a.id === k).entry;

const liveChanged = additions.length > 0 || (PRUNE && stale.length > 0);
if (!WRITE) {
  if (TEMPLATE) {
    const tpl = readTemplate(TEMPLATE);
    const same = tpl && JSON.stringify(tpl.models) === JSON.stringify(ordered);
    console.log(`\ntemplate: ${TEMPLATE} · ${tpl ? Object.keys(tpl.models).length : "?"} models · ${same ? "already in sync" : "would mirror " + Object.keys(ordered).length}`);
  }
  console.log(`\nDRY RUN — would write ${liveChanged ? CONFIG : "(live config already in sync)"} (pass --write)`);
  process.exit(0);
}

// ---- write live config ----------------------------------------------------
if (liveChanged) {
  const backup = `${CONFIG}.bak.9router-sync.${Date.now()}`;
  copyFileSync(CONFIG, backup);
  writeFileSync(CONFIG, JSON.stringify({ ...cfg, providers: { ...cfg.providers, "9router": { ...provider, models: ordered } } }, null, 4) + "\n");
  const check = JSON.parse(readFileSync(CONFIG, "utf8")).providers["9router"].models;
  const missing = additions.filter((a) => !check[a.id]);
  if (missing.length) {
    console.error(`ERROR: wrote ${CONFIG} but ${missing.length} additions are absent — restore ${backup}`);
    process.exit(1);
  }
  console.log(`\nBackup: ${backup}`);
  console.log(`Wrote : ${CONFIG} · ${Object.keys(check).length} models total`);
} else {
  console.log(`\nLive config already in sync: ${CONFIG} · ${Object.keys(models).length} models`);
}

// ---- mirror into the dotfile template -------------------------------------
function readTemplate(file) {
  if (!existsSync(file)) return null;
  try {
    const parsed = JSON.parse(readFileSync(file, "utf8"));
    const m = parsed?.providers?.["9router"]?.models;
    return m ? { parsed, models: m } : null;
  } catch (e) {
    console.warn(`WARN: cannot parse template ${file}: ${e.message}`);
    return null;
  }
}

if (TEMPLATE) {
  const raw = existsSync(TEMPLATE) ? readFileSync(TEMPLATE, "utf8") : null;
  const tpl = readTemplate(TEMPLATE);
  if (!tpl) {
    console.error(`ERROR: template missing providers.9router.models: ${TEMPLATE}`);
    process.exit(1);
  }
  const next = { ...tpl.parsed, providers: { ...tpl.parsed.providers, "9router": { ...tpl.parsed.providers["9router"], models: ordered } } };
  // Preserve the template's own formatting: the first indented line sets the
  // indent width, and the newline style is mirrored from the original file.
  const indent = Number(raw?.match(/\n( +)"/)?.[1].length) || 2;
  const trailingNewline = raw ? raw.endsWith("\n") : false;
  const rendered = JSON.stringify(next, null, indent) + (trailingNewline ? "\n" : "");
  if (rendered === raw) {
    console.log(`Template already in sync: ${TEMPLATE} · ${Object.keys(tpl.models).length} models`);
  } else {
    writeFileSync(TEMPLATE, rendered);
    const verify = JSON.parse(readFileSync(TEMPLATE, "utf8")).providers["9router"].models;
    if (JSON.stringify(verify) !== JSON.stringify(ordered)) {
      console.error(`ERROR: template write did not round-trip: ${TEMPLATE}`);
      process.exit(1);
    }
    console.log(`Template: ${TEMPLATE} · ${Object.keys(tpl.models).length} -> ${Object.keys(verify).length} models`);
  }
}
