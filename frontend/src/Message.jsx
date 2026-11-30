import { Children, isValidElement, useState } from "react";
import Markdown from "react-markdown";
import remarkGfm from "remark-gfm";

// علامة الصورة بتظهر لحظيًا أثناء البث لو النموذج كتبها بنفسه، فبنخفيها (حتى لو لسه مقفلتش)
const IMAGE_TAG = /\[\[\s*IMAGE[\s\S]*?(\]\]|$)/gi;
export const visibleText = (t) => (t || "").replace(IMAGE_TAG, "").replace(/\n{3,}/g, "\n\n").trim();

export function useCopy() {
  const [copied, setCopied] = useState(false);
  const copy = async (text) => {
    try { await navigator.clipboard.writeText(text); setCopied(true); setTimeout(() => setCopied(false), 1500); } catch { /* المتصفح رفض */ }
  };
  return [copied, copy];
}

const textOf = (node) => {
  if (typeof node === "string") return node;
  if (Array.isArray(node)) return node.map(textOf).join("");
  return isValidElement(node) ? textOf(node.props.children) : "";
};

function CodeBlock({ children }) {
  const [copied, copy] = useCopy();
  const code = Children.toArray(children)[0];
  const lang = (code?.props?.className || "").replace("language-", "");
  const text = textOf(code).replace(/\n$/, "");
  return (
    <div className="code" dir="ltr">
      <div className="code-bar">
        <span>{lang || "code"}</span>
        <button type="button" onClick={() => copy(text)}>{copied ? "اتنسخ" : "نسخ"}</button>
      </div>
      <pre>{children}</pre>
    </div>
  );
}

const MD = {
  pre: CodeBlock,
  a: ({ href, children }) => <a href={href} target="_blank" rel="noreferrer">{children}</a>,
  table: ({ children }) => <div className="md-table"><table>{children}</table></div>,
};

export function Prose({ text, streaming = false }) {
  // أثناء البث فيه مؤشر كتابة بيتحرك ورا آخر كلمة
  return <div className={streaming ? "prose streaming" : "prose"}><Markdown remarkPlugins={[remarkGfm]} components={MD}>{text}</Markdown></div>;
}

const STEP_TEXT = {
  web_search: { running: "بيدوّر على", done: "دوّر على", error: "البحث ما اشتغلش" },
  generate_image: { running: "بيرسم الصورة", done: "الصورة جاهزة", error: "الصورة ما اتعملتش" },
};

// خطوات الإيجنت بالترتيب: بحث، صورة... كل خطوة بحالتها ومصادرها
export function Steps({ steps }) {
  if (!steps?.length) return null;
  return (
    <ol className="steps" aria-label="خطوات الرد">
      {steps.map((s) => (
        <li key={s.id} className={`step ${s.status}`}>
          <span className="step-line">
            <span className="step-dot" aria-hidden="true" />
            <span>{STEP_TEXT[s.tool]?.[s.status] || s.tool}{s.label ? `: ${s.label}` : ""}{s.status === "running" ? "…" : ""}</span>
          </span>
          {s.sources?.length > 0 && (
            <span className="step-sources">
              {s.sources.map((x) => <a key={x.url} href={x.url} target="_blank" rel="noreferrer">{x.title}</a>)}
            </span>
          )}
        </li>
      ))}
    </ol>
  );
}
