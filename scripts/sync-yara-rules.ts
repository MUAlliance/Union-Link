import { createHash } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { spawnSync } from "node:child_process";

const DEFAULT_URL = "https://github.com/YARAHQ/yara-forge/releases/latest/download/yara-forge-rules-core.zip";

async function main() {
  const args = process.argv.slice(2);
  const url = args.find(a => a.startsWith("--url="))?.slice(6) ?? process.env.YARA_FORGE_URL ?? DEFAULT_URL;
  const expectedSha256 = args.find(a => a.startsWith("--sha256="))?.slice(9) ?? process.env.YARA_FORGE_SHA256 ?? "";
  const outDir = resolve(process.env.YARA_RULES_DIR?.trim() || join(process.cwd(), "rules", "yara-x"));
  const communityDir = join(outDir, "warn", "community");
  const yrBin = process.env.YARA_BIN?.trim() || "yr";

  console.log(`Downloading YARA-X community ruleset from ${url} ...`);
  const response = await fetch(url, { redirect: "follow" });
  if (!response.ok) {
    throw new Error(`Failed to fetch ruleset: HTTP ${response.status}`);
  }
  const bytes = Buffer.from(await response.arrayBuffer());
  const actualSha256 = createHash("sha256").update(bytes).digest("hex");
  if (expectedSha256 && actualSha256 !== expectedSha256.toLowerCase()) {
    throw new Error(`SHA-256 mismatch: expected ${expectedSha256}, got ${actualSha256}`);
  }

  await mkdir(communityDir, { recursive: true });
  const archivePath = join(communityDir, "yara-forge-rules-core.zip");
  await writeFile(archivePath, bytes);
  const manifestPath = join(communityDir, "ruleset-manifest.json");
  await writeFile(
    manifestPath,
    JSON.stringify({ sourceUrl: url, archiveSha256: actualSha256, downloadedAt: new Date().toISOString() }, null, 2) + "\n",
  );
  console.log(`Saved archive (${bytes.length} bytes, sha256=${actualSha256}) to ${archivePath}`);
  console.log(`Extract the reviewed .yar file(s) into ${communityDir} and run "${yrBin} compile" to verify compatibility.`);

  const check = spawnSync(yrBin, ["--version"], { encoding: "utf8" });
  if (check.status === 0) {
    console.log(`Detected local YARA-X CLI: ${check.stdout.trim()}`);
  } else {
    console.warn(`Local "${yrBin}" binary not found in PATH; verify compilation on the target Worker host.`);
  }
}

main().catch(error => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exit(1);
});
