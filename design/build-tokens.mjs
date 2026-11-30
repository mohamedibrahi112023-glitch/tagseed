// Generates platform files from design/tokens.json.
// Usage: node design/build-tokens.mjs
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const t = JSON.parse(readFileSync(join(root, "design/tokens.json"), "utf8"));
const px = (v) => `${v}px`;
const block = (entries) => entries.map(([k, v]) => `  --${k}: ${v};`).join("\n");

function css() {
  const scale = [
    ...Object.entries(t.brand).map(([k, v]) => [`brand-${k}`, v]),
    ["font", `'${t.font.family}', ${t.font.fallback}`],
    ...Object.entries(t.font.weight).map(([k, v]) => [`w-${k}`, v]),
    ...Object.entries(t.size).map(([k, v]) => [`fs-${k}`, px(v)]),
    ...Object.entries(t.leading).map(([k, v]) => [`lh-${k}`, v]),
    ...Object.entries(t.space).map(([k, v]) => [`sp-${k}`, px(v)]),
    ...Object.entries(t.radius).map(([k, v]) => [`r-${k}`, px(v)]),
    ...Object.entries(t.control).map(([k, v]) => [`ctl-${k}`, px(v)]),
    ...Object.entries(t.motion).map(([k, v]) => [`dur-${k}`, `${v}ms`]),
    ...Object.entries(t.layout).map(([k, v]) => [`w-${k}`, px(v)]),
  ];
  const light = Object.entries(t.color.light);
  const dark = Object.entries(t.color.dark);
  return `/* Generated from design/tokens.json by design/build-tokens.mjs. Do not edit by hand. */
:root {
${block(scale)}
}
:root {
  color-scheme: light;
${block(light)}
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    color-scheme: dark;
${block(dark).replace(/^/gm, "  ")}
  }
}
:root[data-theme="dark"] {
  color-scheme: dark;
${block(dark)}
}
`;
}

writeFileSync(join(root, "frontend/src/tokens.css"), css());
console.log("wrote frontend/src/tokens.css");
