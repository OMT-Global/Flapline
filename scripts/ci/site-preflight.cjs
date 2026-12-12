const { execFileSync } = require("node:child_process");
const { resolve4, resolve6 } = require("node:dns/promises");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");

const domain = "flapline.app";

function checkSettings(site, live) {
  if (site.build_type !== "workflow") throw Error("Select GitHub Actions as the Pages source.");
  if (site.cname !== domain) throw Error(`Set the custom domain in Pages to ${domain}.`);
  if (live && !site.https_enforced) throw Error("Enable Enforce HTTPS after certificate issuance.");
}

function checkDNS(ipv4, ipv6) {
  const addresses = [0, 1, 2, 3];
  const expected4 = addresses.map(i => `185.199.${108 + i}.153`);
  const expected6 = addresses.map(i => `2606:50c0:800${i}::153`);
  const matches = (actual, expected) =>
    actual.length === expected.length && expected.every(ip => actual.includes(ip));
  if (!matches(ipv4, expected4) || (ipv6.length && !matches(ipv6, expected6))) {
    throw Error("Correct the apex A and optional AAAA records for GitHub Pages.");
  }
}

async function preflight(live) {
  const cname = readFileSync(join(__dirname, "../../website/CNAME"), "utf8").trim();
  if (cname !== domain) throw Error(`Restore ${domain} in website/CNAME.`);
  let site;
  try {
    site = JSON.parse(execFileSync("gh", ["api", "repos/{owner}/{repo}/pages"], {
      encoding: "utf8", timeout: 15000, stdio: ["ignore", "pipe", "ignore"]
    }));
  } catch {
    throw Error("Cannot read Pages settings. Check GitHub CLI authentication, Pages access and site enablement.");
  }
  checkSettings(site, live);
  if (!live) return;
  const ipv6 = await resolve6(domain).catch(error => {
    if (error.code === "ENODATA") return [];
    throw error;
  });
  checkDNS(await resolve4(domain), ipv6);
  const page = await fetch(`https://${domain}/`, {
    signal: AbortSignal.timeout(15000), redirect: "error"
  });
  if (!page.ok || !(await page.text()).includes('data-board="FLAPLINE"')) {
    throw Error("The public HTTPS page did not serve the Flapline board.");
  }
}

if (require.main === module) {
  preflight(process.argv.includes("--live")).then(() => {
    console.log("Requested website checks passed.");
  }).catch(error => {
    console.error(error.message, "See docs/release/public-launch.md for recovery.");
    process.exitCode = 1;
  });
}

module.exports = { checkSettings, checkDNS };
