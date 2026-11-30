// Generates platform files from design/tokens.json.
// Usage: node design/build-tokens.mjs
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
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

// "#28356E" -> Color(0xFF28356E), "rgba(27,37,82,.45)" -> Color(0x731B2552)
function dartColor(v) {
  const hex = (n) => Math.round(n).toString(16).padStart(2, "0").toUpperCase();
  if (v.startsWith("#")) return `Color(0xFF${v.slice(1).toUpperCase()})`;
  const [r, g, b, a = 1] = v.match(/[\d.]+/g).map(Number);
  return `Color(0x${hex(a * 255)}${hex(r)}${hex(g)}${hex(b)})`;
}
const camel = (k) => k.replace(/-([a-z0-9])/g, (_, c) => c.toUpperCase()).replace(/^(\d)/, "s$1");

function dart() {
  const names = Object.keys(t.color.light);
  const fields = names.map((k) => `  final Color ${camel(k)};`).join("\n");
  const ctor = names.map((k) => `required this.${camel(k)}`).join(", ");
  const scheme = (mode) => names.map((k) => `    ${camel(k)}: ${dartColor(t.color[mode][k])},`).join("\n");
  const lerp = names.map((k) => `      ${camel(k)}: Color.lerp(${camel(k)}, o.${camel(k)}, t)!,`).join("\n");
  const consts = (cls, obj, fmt = (v) => `${v}.0`, prefix = "") =>
    `abstract final class ${cls} {\n${Object.entries(obj).map(([k, v]) => `  static const double ${prefix}${camel(k)} = ${fmt(v)};`).join("\n")}\n}`;
  return `// Generated from design/tokens.json by design/build-tokens.mjs. Do not edit by hand.
import 'package:material_ui/material_ui.dart';

/// Semantic colors, same names as the CSS variables (bg -> --bg, inkMuted -> --ink-muted).
@immutable
class TagseedColors extends ThemeExtension<TagseedColors> {
  const TagseedColors({${ctor}});
${fields}

  static const light = TagseedColors(
${scheme("light")}
  );

  static const dark = TagseedColors(
${scheme("dark")}
  );

  @override
  TagseedColors copyWith() => this;

  @override
  TagseedColors lerp(TagseedColors? o, double t) {
    if (o == null) return this;
    return TagseedColors(
${lerp}
    );
  }
}

abstract final class TagseedFont {
  static const family = '${t.font.family}';
${Object.entries(t.font.weight).map(([k, v]) => `  static const ${k} = FontWeight.w${v};`).join("\n")}
}

${consts("TagseedSize", t.size, undefined, "")}

${consts("TagseedSpace", t.space, undefined, "")}

${consts("TagseedRadius", t.radius)}

${consts("TagseedControl", t.control)}

${consts("TagseedLayout", t.layout)}

abstract final class TagseedLeading {
${Object.entries(t.leading).map(([k, v]) => `  static const double ${k} = ${v};`).join("\n")}
}

abstract final class TagseedMotion {
${Object.entries(t.motion).map(([k, v]) => `  static const ${k} = Duration(milliseconds: ${v});`).join("\n")}
}
`;
}

writeFileSync(join(root, "frontend/src/tokens.css"), css());
console.log("wrote frontend/src/tokens.css");
const dartPath = join(root, "mobile/lib/theme/tokens.dart");
mkdirSync(dirname(dartPath), { recursive: true });
writeFileSync(dartPath, dart());
console.log("wrote mobile/lib/theme/tokens.dart");
