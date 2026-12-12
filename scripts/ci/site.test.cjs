const test = require("node:test");
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const { checkSettings, checkDNS } = require("./site-preflight.cjs");
const { messagePages } = require("../../website/app.js");

test("keep composed emoji together across a twelve-panel boundary", () => {
  const pages = messagePages("abcdefghijk👩🏾‍💻z\r\n  \n🚆");
  assert.deepEqual(pages.map(page => page.join("").trim()), ["ABCDEFGHIJK👩🏾‍💻", "Z", "🚆"]);
  assert.ok(pages.every(page => page.length === 12));
});

test("center a single message or clear the board when the editor is empty", () => {
  assert.equal(messagePages("hi")[0].join(""), "     HI     ");
  assert.deepEqual(messagePages(" \n"), [Array(12).fill(" ")]);
});

test("offer both build guides and include the native screenshot before release", () => {
  const asset = name => readFileSync(join(__dirname, "../../website", name));
  const html = asset("index.html").toString();
  assert.match(html, /Flapline#macos"/);
  assert.match(html, /Flapline\/blob\/main\/Windows\/README.md"/);
  assert.match(html, /rounded coordinates and your IP address/);
  assert.match(html, /https:\/\/open-meteo\.com\/en\/terms/);
  assert.doesNotMatch(html, /releases\/latest/);
  assert.match(html, /src="board.png"/);
  assert.equal(asset("board.png").toString("ascii", 1, 4), "PNG");
  assert.equal(asset("CNAME").toString().trim(), "flapline.app");
});

test("block an incorrect deployment source or domain without requiring HTTPS before bootstrap", () => {
  const site = {build_type: "workflow", cname: "flapline.app"};
  checkSettings(site, false);
  assert.throws(() => checkSettings({...site, build_type: "legacy"}), /source/);
  assert.throws(() => checkSettings({...site, cname: null}), /domain/);
  assert.throws(() => checkSettings(site, true), /HTTPS/);
  checkSettings({...site, https_enforced: true}, true);
});

test("require the Pages A set and reject stale optional AAAA records", () => {
  const addresses = ["185.199.111.153", "185.199.108.153", "185.199.109.153", "185.199.110.153"];
  checkDNS(addresses, []);
  assert.throws(() => checkDNS(addresses.slice(1), []), /apex/);
  assert.throws(() => checkDNS(addresses, ["::1"]), /apex/);
});
