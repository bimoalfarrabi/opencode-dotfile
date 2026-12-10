#!/usr/bin/env node
/**
 * sync-direct-models.mjs — keep OpenCode's direct-provider model lists current.
 *
 * Providers:
 *   octa-labs  custom OpenAI-compatible provider; the full chat catalog is
 *              generated from https://octalabs.id/v1/models
 *   kenari     official models.dev provider; only the models the provider
 *              exposes beyond models.dev are added under providers.kenari.models
 *
 * The script merges, never rewrites existing entries, unless --prune or
 * --update-limits is passed. It writes both the live config and the dotfile
 * template, each with its own indentation and a timestamped backup.
 *
 * USAGE
 *   node scripts/sync-direct-models.mjs                 # dry run
 *   node scripts/sync-direct-models.mjs --write         # live + template
 *   node scripts/sync-direct-models.mjs --write --prune
 *   node scripts/sync-direct-models.mjs --write --update-limits
 *   node scripts/sync-direct-models.mjs --only octa-labs
 *
 * Keys are resolved from the process env, then ~/.config/opencode/service.json
 * (env map), then OpenCode's auth store for Kenari. Keys are never printed.
 */
import { readFileSync, writeFileSync, copyFileSync, existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const HOME = process.env.HOME || process.env.USERPROFILE;
const REPO = join(dirname(fileURLToPath(import.meta.url)), "..");
const argv = process.argv.slice(2);
const has = (f) => argv.includes(f);
const val = (f, d) => {
  const i = argv.indexOf(f);
  return i >= 0 && argv[i + 1] && !argv[i + 1].startsWith("--") ? argv[i + 1] : d;
};

const WRITE = has("--write");
const PRUNE = has("--prune");
const UPDATE_LIMITS = has("--update-limits");
const ONLY = new Set((val("--only", "octa-labs,kenari") || "").split(",").map((s) => s.trim()).filter(Boolean));
const LIVE = val("--config", join(HOME, ".config", "opencode", "opencode.json"));
const TEMPLATE = val("--template", join(REPO, "config", "opencode.json.template"));
const PROVIDERS = {
  "octa-labs": {
    id: "octa-labs",
    name: "Octalabs",
    package: "@opencode/ai/providers/openai-compatible",
    baseURL: "https://octalabs.id/v1",
    keyEnv: "OCTA_LABS_API_KEY",
  },
  kenari: {
    id: "kenari",
    name: "Kenari",
    baseURL: "https://kenari.id/v1",
    keyEnv: "KENARI_API_KEY",
  },
};
const PREFER = ["kenari", "openai", "anthropic", "google", "x-ai", "zhipuai", "moonshotai", "deepseek", "alibaba", "minimax", "meta"];
const DEFAULT_EFFORT = ["low", "medium", "high", "max"];

function readJson(path) {
  return JSON.parse(readFileSync(path, "utf8"));
}

function resolveKey(provider) {
  if (process.env[provider.keyEnv]) return process.env[provider.keyEnv];
  try {
    const svc = readJson(join(HOME, ".config", "opencode", "service.json"));
    if (svc?.env?.[provider.keyEnv]) return svc.env[provider.keyEnv];
  } catch {}
  if (provider.id === "kenari") {
    try {
      const auth = readJson(join(HOME, ".local", "share", "opencode", "auth.json"));
      if (auth?.kenari?.key) return auth.kenari.key;
    } catch {}
  }
  return null;
}

async function fetchJson(url, key) {
  const res = await fetch(url, { headers: key ? { Authorization: `Bearer ${key}` } : {} });
  if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
  return res.json();
}

const norm = (s) => s.toLowerCase().replace(/[:@].*$/, "").replace(/[._]/g, "-");
const effortValues = (model) => {
  const opt = (model?.reasoning_options || []).find((o) => o.type === "effort");
  return (opt?.values || []).filter((v) => v !== "none");
};
const hasNone = (model) => (model?.reasoning_options || []).some((o) => o.type === "effort" && o.values?.includes("none"));

function mdIndex(modelsDev) {
  const index = new Map();
  for (const [provider, prov] of Object.entries(modelsDev || {})) {
    for (const [id, model] of Object.entries(prov.models || {})) {
      const key = norm(id);
      if (!index.has(key)) index.set(key, []);
      index.get(key).push({ provider, model, id });
    }
  }
  return index;
}

function mdFind(index, id) {
  const candidates = index.get(norm(id)) || [];
  // Exact id wins over the norm-fuzzy form: a ":free" variant must not
  // inherit the paid entry's cost.
  const exact = candidates.filter((c) => c.id === id);
  const pool = exact.length ? exact : candidates;
  for (const preferred of PREFER) {
    const hit = pool.find((c) => c.provider === preferred);
    if (hit) return hit.model;
  }
  return pool[0]?.model || null;
}

function reasoningFromMd(md) {
  if (!md?.reasoning) return { supported: false };
  const effort = effortValues(md);
  return {
    supported: true,
    ...(effort.length ? { effort } : {}),
    ...(hasNone(md) ? { toggle: true } : {}),
  };
}

function capabilitiesFromMd(md) {
  const input = ["text"];
  if (md?.modalities?.input?.includes("image")) input.push("image");
  return {
    input,
    output: ["text"],
    tools: md?.tool_call !== false,
    reasoning: reasoningFromMd(md),
  };
}

function limitFromMd(md) {
  return md?.limit?.context && md?.limit?.output
    ? { context: md.limit.context, output: md.limit.output }
    : undefined;
}

function costFromMd(md) {
  if (!md?.cost) return undefined;
  return {
    input: md.cost.input,
    output: md.cost.output,
    ...(md.cost.cache_read != null ? { cache_read: md.cost.cache_read } : {}),
    ...(md.cost.cache_write != null ? { cache_write: md.cost.cache_write } : {}),
  };
}

function octaEntry(model, md) {
  const caps = Array.isArray(model.capabilities) ? model.capabilities : [];
  const input = ["text"];
  if (caps.includes("vision") || md?.modalities?.input?.includes("image")) input.push("image");
  const context = model.context_tokens ?? md?.limit?.context;
  const output = model.max_output_tokens ?? md?.limit?.output;
  const cost = model.pricing
    ? {
        input: model.pricing.input_usd_per_million ?? 0,
        output: model.pricing.output_usd_per_million ?? 0,
        ...(model.pricing.cache_read_usd_per_million != null ? { cache_read: model.pricing.cache_read_usd_per_million } : {}),
        ...(model.pricing.cache_write_usd_per_million != null ? { cache_write: model.pricing.cache_write_usd_per_million } : {}),
      }
    : costFromMd(md);
  return {
    name: model.id,
    ...(context && output ? { limit: { context, output } } : {}),
    capabilities: {
      input,
      output: ["text"],
      tools: caps.includes("tool_calling") || md?.tool_call === true,
      // Octa's /models does not publish reasoning controls. Offering variants
      // inferred from a models.dev namesake can send unsupported parameters.
      reasoning: model.reasoning ? reasoningFromMd(md) : { supported: false },
    },
    ...(cost && typeof cost.input === "number" && typeof cost.output === "number" ? { cost } : {}),
  };
}

function kenariExtraEntry(model, md) {
  const input = ["text"];
  if (model.modalities?.input?.includes("image")) input.push("image");
  const levels = model.supported_reasoning_levels || model.reasoning_options || [];
  const effort = levels.filter((v) => v !== "none");
  const reasoning = model.reasoning
    ? { supported: true, ...(effort.length ? { effort } : {}), ...(levels.includes("none") ? { toggle: true } : {}) }
    : { supported: false };
  const context = model.context_length ?? md?.limit?.context;
  const output = model.max_output_tokens ?? md?.limit?.output;
  const cost = costFromMd(md);
  return {
    // pricing.free marks Kenari's free tier; the suffix keeps the picker unambiguous.
    name: (model.name || model.id) + (model.pricing?.free === true ? " (free)" : ""),
    ...(context && output ? { limit: { context, output } } : {}),
    capabilities: {
      input,
      output: ["text"],
      tools: model.tool_call !== false,
      reasoning,
    },
    ...(cost ? { cost } : {}),
  };
}

function mergeProvider(config, provider, entries, prune, updateLimits, keep = new Set()) {
  config.providers = config.providers || {};
  const current = config.providers[provider.id] || {};
  const next = { ...current };
  if (provider.package) {
    next.name ??= provider.name;
    next.package ??= provider.package;
    next.settings ??= { baseURL: provider.baseURL, apiKey: `{env:${provider.keyEnv}}` };
  }
  const models = { ...(current.models || {}) };
  const added = [];
  const removed = [];
  const updated = [];
  for (const [id, entry] of Object.entries(entries)) {
    if (!(id in models)) {
      models[id] = entry;
      added.push(id);
      continue;
    }
    if (updateLimits && entry.limit && JSON.stringify(models[id].limit) !== JSON.stringify(entry.limit)) {
      models[id] = { ...models[id], limit: entry.limit };
      updated.push(id);
    }
  }
  if (prune) {
    // entries only carries the provider's extras; `keep` holds the official
    // catalog ids so --prune does not delete them.
    for (const id of Object.keys(models)) {
      if (!(id in entries) && !keep.has(id)) {
        delete models[id];
        removed.push(id);
      }
    }
  }
  const ordered = {};
  for (const id of Object.keys(models).sort()) ordered[id] = models[id];
  next.models = ordered;
  config.providers[provider.id] = next;
  return { added, removed, updated };
}

function writeTarget(path, config) {
  const raw = readFileSync(path, "utf8");
  const indent = Number(raw.match(/\n( +)"/)?.[1]?.length) || 2;
  const trailing = raw.endsWith("\n");
  const out = JSON.stringify(config, null, indent) + (trailing ? "\n" : "");
  if (out === raw) return { changed: false };
  if (WRITE) {
    const backup = `${path}.bak.direct-models.${Date.now()}`;
    copyFileSync(path, backup);
    writeFileSync(path, out);
    JSON.parse(readFileSync(path, "utf8"));
    return { changed: true, backup };
  }
  return { changed: true };
}

async function main() {
  const modelsDev = await fetchJson("https://models.dev/api.json").catch(() => null);
  const index = mdIndex(modelsDev);
  const officialKenari = new Set(Object.keys(modelsDev?.kenari?.models || {}));
  const entriesByProvider = {};

  if (ONLY.has("octa-labs")) {
    const p = PROVIDERS["octa-labs"];
    const key = resolveKey(p);
    if (!key) throw new Error(`${p.keyEnv} missing (env, service.json)`);
    const payload = await fetchJson(p.baseURL.replace(/\/+$/, "") + "/models", key);
    const list = (payload.data || []).filter((m) => Array.isArray(m.capabilities) && m.capabilities.includes("text_generation"));
    entriesByProvider[p.id] = Object.fromEntries(
      list.map((m) => [m.id, octaEntry(m, mdFind(index, m.id))]),
    );
    console.log(`octa-labs: ${list.length} chat models from provider`);
  }

  if (ONLY.has("kenari")) {
    const p = PROVIDERS.kenari;
    if (!modelsDev?.kenari?.models) {
      console.warn("kenari: models.dev unavailable — skipping extras (official catalog still applies)");
    } else {
      const key = resolveKey(p);
      if (!key) throw new Error(`${p.keyEnv} missing (env, service.json, auth.json)`);
      const payload = await fetchJson(p.baseURL.replace(/\/+$/, "") + "/models", key);
      const list = (payload.data || []).filter(
        (m) =>
          (m.endpoints || []).includes("chat") &&
          (m.modalities?.output || []).includes("text") &&
          !officialKenari.has(m.id),
      );
      entriesByProvider[p.id] = Object.fromEntries(
        list.map((m) => [m.id, kenariExtraEntry(m, mdFind(index, m.id))]),
      );
      console.log(`kenari: ${officialKenari.size} official + ${list.length} extras`);
    }
  }

  for (const path of [LIVE, TEMPLATE]) {
    if (!existsSync(path)) continue;
    const config = readJson(path);
    console.log(`\n${path}`);
    for (const [id, entries] of Object.entries(entriesByProvider)) {
      const result = mergeProvider(config, PROVIDERS[id], entries, PRUNE, UPDATE_LIMITS, id === "kenari" ? officialKenari : new Set());
      console.log(
        `  ${id}: ${Object.keys(entries).length} available · +${result.added.length} add` +
          (UPDATE_LIMITS ? ` · ~${result.updated.length} limit update` : "") +
          (PRUNE ? ` · -${result.removed.length} prune` : ""),
      );
      if (result.added.length) console.log(`    + ${result.added.slice(0, 8).join(", ")}${result.added.length > 8 ? ", …" : ""}`);
      if (UPDATE_LIMITS && result.updated.length) console.log(`    ~ ${result.updated.slice(0, 8).join(", ")}${result.updated.length > 8 ? ", …" : ""}`);
      if (PRUNE && result.removed.length) console.log(`    - ${result.removed.slice(0, 8).join(", ")}${result.removed.length > 8 ? ", …" : ""}`);
    }
    const result = writeTarget(path, config);
    if (!result.changed) console.log("  already in sync");
    else if (WRITE) console.log(`  wrote (backup: ${result.backup})`);
    else console.log("  DRY RUN — pass --write to apply");
  }
}

main().catch((err) => {
  console.error(`ERROR: ${err.message}`);
  process.exit(1);
});
