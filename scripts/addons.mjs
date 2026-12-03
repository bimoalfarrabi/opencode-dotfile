#!/usr/bin/env node
/**
 * Cek/update addon binary yang dipasang setup-linux.sh.
 *
 *   node scripts/addons.mjs check
 *   node scripts/addons.mjs update [nama ...] [--dry-run]
 *
 * Windows memakai winget (lihat docs/addons.md):
 *   winget upgrade --include-unknown
 *   winget upgrade --all --include-unknown
 */
import {
  chmodSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { homedir, tmpdir } from "node:os";
import { basename, dirname, join } from "node:path";
import { execFileSync } from "node:child_process";

const HOME = homedir();
const BIN = join(HOME, ".local", "bin");
const ZSH_FUNCTIONS = join(HOME, ".local", "share", "zsh", "site-functions");
const MAN1 = join(HOME, ".local", "share", "man", "man1");
const ARM = process.arch === "arm64";
const TRIPLE = ARM ? "aarch64-unknown-linux-musl" : "x86_64-unknown-linux-musl";
const JQ_ARCH = ARM ? "arm64" : "amd64";
const LAZYGIT_ARCH = ARM ? "arm64" : "x86_64";
const ZLIB_ARCH = ARM ? "arm64" : "x86_64";

const ADDONS = [
  {
    name: "zoxide",
    repo: "ajeetdsouza/zoxide",
    cmd: ["zoxide", "--version"],
    parse: (out) => out.match(/zoxide\s+(\S+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateZoxide,
  },
  {
    name: "fzf",
    repo: "junegunn/fzf",
    cmd: ["fzf", "--version"],
    parse: (out) => out.match(/^(\S+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateFzf,
  },
  {
    name: "ripgrep",
    repo: "BurntSushi/ripgrep",
    cmd: ["rg", "--version"],
    parse: (out) => out.match(/ripgrep\s+(\S+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateRipgrep,
  },
  {
    name: "tldr",
    repo: "tldr-pages/tlrc",
    cmd: ["tldr", "--version"],
    parse: (out) => out.match(/tlrc\s+(v?\S+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateTldr,
  },
  {
    name: "atuin",
    repo: "atuinsh/atuin",
    cmd: ["atuin", "--version"],
    parse: (out) => out.match(/atuin\s+(\S+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateAtuin,
  },
  {
    name: "lazygit",
    repo: "jesseduffield/lazygit",
    cmd: ["lazygit", "--version"],
    parse: (out) => out.match(/version=([^,]+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateLazygit,
  },
  {
    name: "jq",
    repo: "jqlang/jq",
    cmd: ["jq", "--version"],
    parse: (out) => out.match(/jq-(\S+)/)?.[1],
    normalize: (v) => v.replace(/^jq-/, ""),
    update: updateJq,
  },
  {
    name: "zlib",
    repo: "heartleo/zlib",
    cmd: ["zlib", "--version"],
    parse: (out) => out.match(/zlib version\s+(v?\S+)/)?.[1],
    normalize: (v) => v.replace(/^v/, ""),
    update: updateZlib,
  },
];

function usage() {
  console.log("Usage:");
  console.log("  node scripts/addons.mjs check");
  console.log("  node scripts/addons.mjs update [nama ...] [--dry-run]");
  console.log("");
  console.log("Windows:");
  console.log("  winget upgrade --include-unknown");
  console.log("  winget upgrade --all --include-unknown");
  console.log("  Update-Module PSFzf");
}

async function latestTag(repo) {
  const headers = {
    "User-Agent": "opencode-dotfile-addons",
    Accept: "application/vnd.github+json",
  };
  if (process.env.GITHUB_TOKEN) {
    headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
  }
  const res = await fetch(`https://api.github.com/repos/${repo}/releases/latest`, {
    headers,
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const data = await res.json();
  if (!data.tag_name) throw new Error("no tag_name");
  return data.tag_name;
}

function installedVersion(addon) {
  try {
    const out = execFileSync(addon.cmd[0], addon.cmd.slice(1), {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    });
    return addon.parse(out) || "?";
  } catch {
    return null;
  }
}

function compareVersions(a, b) {
  const pa = a.split(".").map((x) => Number.parseInt(x, 10) || 0);
  const pb = b.split(".").map((x) => Number.parseInt(x, 10) || 0);
  for (let i = 0; i < Math.max(pa.length, pb.length); i += 1) {
    const diff = (pa[i] || 0) - (pb[i] || 0);
    if (diff !== 0) return diff;
  }
  return 0;
}

async function check() {
  const rows = [];
  let pending = 0;

  for (const addon of ADDONS) {
    const installed = installedVersion(addon);
    let latest = null;
    let error = null;
    try {
      latest = addon.normalize(await latestTag(addon.repo));
    } catch (err) {
      error = err.message;
    }

    let status;
    if (!installed) {
      status = "not installed";
      pending += 1;
    } else if (!latest) {
      status = `unknown (${error})`;
    } else {
      const cmp = compareVersions(addon.normalize(installed), latest);
      if (cmp < 0) {
        status = "update";
        pending += 1;
      } else if (cmp === 0) {
        status = "ok";
      } else {
        status = "ahead";
      }
    }

    rows.push({
      name: addon.name,
      installed: installed || "-",
      latest: latest || "-",
      status,
    });
  }

  const nameWidth = Math.max(8, ...rows.map((r) => r.name.length));
  const instWidth = Math.max(11, ...rows.map((r) => r.installed.length));
  const latestWidth = Math.max(8, ...rows.map((r) => r.latest.length));
  console.log(
    `${"ADDON".padEnd(nameWidth)}  ${"INSTALLED".padEnd(instWidth)}  ${"LATEST".padEnd(latestWidth)}  STATUS`,
  );
  for (const row of rows) {
    console.log(
      `${row.name.padEnd(nameWidth)}  ${row.installed.padEnd(instWidth)}  ${row.latest.padEnd(latestWidth)}  ${row.status}`,
    );
  }
  console.log(`\n${pending} addon(s) perlu update/install.`);
  console.log("Jalankan: node scripts/addons.mjs update [nama ...]");
  process.exitCode = pending > 0 ? 1 : 0;
}

async function update(names, dryRun) {
  const selected = names.length
    ? ADDONS.filter((addon) => names.includes(addon.name))
    : ADDONS;

  if (names.length && selected.length !== names.length) {
    const known = new Set(selected.map((addon) => addon.name));
    const unknown = names.filter((name) => !known.has(name));
    throw new Error(`addon tidak dikenal: ${unknown.join(", ")}`);
  }

  let changed = 0;
  for (const addon of selected) {
    const installed = installedVersion(addon);
    let latest;
    try {
      latest = addon.normalize(await latestTag(addon.repo));
    } catch (err) {
      console.error(`${addon.name}: gagal cek rilis terbaru (${err.message})`);
      process.exitCode = 1;
      continue;
    }

    if (
      installed &&
      compareVersions(addon.normalize(installed), latest) >= 0
    ) {
      console.log(`${addon.name}: sudah ${installed} (latest ${latest})`);
      continue;
    }

    if (dryRun) {
      console.log(
        `[dry-run] ${addon.name}: ${installed || "missing"} -> ${latest}`,
      );
      continue;
    }

    console.log(`${addon.name}: ${installed || "missing"} -> ${latest}`);
    try {
      await addon.update(latest);
      const after = installedVersion(addon);
      console.log(`${addon.name}: sekarang ${after || "?"}`);
      changed += 1;
    } catch (err) {
      console.error(`${addon.name}: update gagal: ${err.message}`);
      process.exitCode = 1;
    }
  }

  console.log(
    `\n${changed} addon(s) diperbarui${dryRun ? " (dry-run)" : ""}.`,
  );
}

async function download(url, dir) {
  const res = await fetch(url, {
    headers: { "User-Agent": "opencode-dotfile-addons" },
  });
  if (!res.ok) throw new Error(`HTTP ${res.status} untuk ${url}`);
  const buffer = Buffer.from(await res.arrayBuffer());
  const file = join(dir, basename(new URL(url).pathname));
  writeFileSync(file, buffer);
  return file;
}

function extractTar(file, dir) {
  execFileSync("tar", ["-xzf", file, "-C", dir], { stdio: "ignore" });
}

function installBinary(src, dst) {
  mkdirSync(dirname(dst), { recursive: true });
  copyFileSync(src, dst);
  chmodSync(dst, 0o755);
}

function installData(src, dst) {
  mkdirSync(dirname(dst), { recursive: true });
  copyFileSync(src, dst);
  chmodSync(dst, 0o644);
}

async function withTemp(fn) {
  const dir = mkdtempSync(join(tmpdir(), "addons-"));
  try {
    return await fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

async function updateZoxide(version) {
  await withTemp(async (tmp) => {
    const url = `https://github.com/ajeetdsouza/zoxide/releases/download/v${version}/zoxide-${version}-${TRIPLE}.tar.gz`;
    extractTar(await download(url, tmp), tmp);
    installBinary(join(tmp, "zoxide"), join(BIN, "zoxide"));
  });
}

async function updateFzf() {
  execFileSync("git", ["-C", join(HOME, ".fzf"), "pull", "--ff-only"], {
    stdio: "inherit",
  });
  execFileSync(join(HOME, ".fzf", "install"), ["--bin", "--no-update-rc"], {
    stdio: "inherit",
  });
}

async function updateRipgrep(version) {
  await withTemp(async (tmp) => {
    const rootName = `ripgrep-${version}-${TRIPLE}`;
    const url = `https://github.com/BurntSushi/ripgrep/releases/download/${version}/${rootName}.tar.gz`;
    extractTar(await download(url, tmp), tmp);
    const root = join(tmp, rootName);
    installBinary(join(root, "rg"), join(BIN, "rg"));
    if (existsSync(join(root, "complete", "_rg"))) {
      installData(join(root, "complete", "_rg"), join(ZSH_FUNCTIONS, "_rg"));
    }
    if (existsSync(join(root, "doc", "rg.1"))) {
      installData(join(root, "doc", "rg.1"), join(MAN1, "rg.1"));
    }
  });
}

async function updateTldr(version) {
  await withTemp(async (tmp) => {
    const url = `https://github.com/tldr-pages/tlrc/releases/download/v${version}/tlrc-v${version}-${TRIPLE}.tar.gz`;
    extractTar(await download(url, tmp), tmp);
    installBinary(join(tmp, "tldr"), join(BIN, "tldr"));
    if (existsSync(join(tmp, "completions", "_tldr"))) {
      installData(join(tmp, "completions", "_tldr"), join(ZSH_FUNCTIONS, "_tldr"));
    }
    if (existsSync(join(tmp, "tldr.1"))) {
      installData(join(tmp, "tldr.1"), join(MAN1, "tldr.1"));
    }
  });
}

async function updateAtuin(version) {
  await withTemp(async (tmp) => {
    const rootName = `atuin-${TRIPLE}`;
    const url = `https://github.com/atuinsh/atuin/releases/download/v${version}/${rootName}.tar.gz`;
    extractTar(await download(url, tmp), tmp);
    installBinary(join(tmp, rootName, "atuin"), join(BIN, "atuin"));

    const compDir = join(tmp, "comp");
    mkdirSync(compDir, { recursive: true });
    try {
      execFileSync(
        join(BIN, "atuin"),
        ["gen-completions", "--shell", "zsh", "--out-dir", compDir],
        { stdio: "ignore" },
      );
      if (existsSync(join(compDir, "_atuin"))) {
        installData(join(compDir, "_atuin"), join(ZSH_FUNCTIONS, "_atuin"));
      }
    } catch {
      // completion fails only if Atuin can't run outside a shell; binary is still updated
    }
  });
}

async function updateLazygit(version) {
  await withTemp(async (tmp) => {
    const url = `https://github.com/jesseduffield/lazygit/releases/download/v${version}/lazygit_${version}_linux_${LAZYGIT_ARCH}.tar.gz`;
    extractTar(await download(url, tmp), tmp);
    installBinary(join(tmp, "lazygit"), join(BIN, "lazygit"));

    const completion = execFileSync(
      join(BIN, "lazygit"),
      ["completion", "zsh"],
      { encoding: "utf8" },
    );
    mkdirSync(ZSH_FUNCTIONS, { recursive: true });
    writeFileSync(join(ZSH_FUNCTIONS, "_lazygit"), completion);
    chmodSync(join(ZSH_FUNCTIONS, "_lazygit"), 0o644);
  });
}

async function updateJq(version) {
  await withTemp(async (tmp) => {
    const url = `https://github.com/jqlang/jq/releases/download/jq-${version}/jq-linux-${JQ_ARCH}`;
    installBinary(await download(url, tmp), join(BIN, "jq"));
  });
}

async function updateZlib(version) {
  await withTemp(async (tmp) => {
    const url = `https://github.com/heartleo/zlib/releases/download/v${version}/zlib_${version}_linux_${ZLIB_ARCH}.tar.gz`;
    extractTar(await download(url, tmp), tmp);
    installBinary(join(tmp, "zlib"), join(BIN, "zlib"));
  });
}

async function main() {
  if (process.platform !== "linux") {
    console.log("Script ini untuk WSL/Linux. Di Windows gunakan winget:");
    console.log("  winget upgrade --include-unknown");
    console.log("  winget upgrade --all --include-unknown");
    console.log("  Update-Module PSFzf");
    return;
  }

  const args = process.argv.slice(2);
  const command = args.shift();

  if (!command || command === "help" || command === "--help" || command === "-h") {
    usage();
    return;
  }

  if (command === "check") {
    await check();
    return;
  }

  if (command === "update") {
    const dryRun = args.includes("--dry-run");
    const names = args.filter((arg) => !arg.startsWith("-"));
    try {
      await update(names, dryRun);
    } catch (err) {
      console.error(`Error: ${err.message}`);
      process.exitCode = 1;
    }
    return;
  }

  usage();
  process.exitCode = 2;
}

await main();
