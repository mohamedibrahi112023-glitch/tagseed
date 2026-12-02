import { useCallback, useEffect, useRef, useState } from "react";
import { Canvas, Ellipse, FabricImage, FabricText, Group, Line, PencilBrush, Point, Rect, Textbox, filters, loadSVGFromString, util } from "fabric";
import { EMOJI, STICKERS } from "./stickers.js";
import { api } from "./api.js";
import { sendToChat, takeForStudio } from "./handoff.js";
import { prepareFile } from "./media.js";
import { ThemeToggle } from "./theme.jsx";

// استوديو الصور: محرر يدوي بطبقات زي فوتوشوب، فوق fabric.js.
// المستند ليه مقاس حقيقي (W×H)، واللوحة بتتعرض بزوم. التصدير دايمًا بالمقاس الحقيقي.

const PROPS = ["name", "tsAdj", "tsLocked", "tsEraser", "tsErase", "selectable", "evented", "hasControls",
  "lockMovementX", "lockMovementY", "lockScalingX", "lockScalingY", "lockRotation"];
const CROP = "__crop";
const MAX_SIDE = 4096;
const PRESET_SIZES = [
  { id: "square", label: "مربع 1080", w: 1080, h: 1080 },
  { id: "story", label: "ستوري 1080×1920", w: 1080, h: 1920 },
  { id: "post", label: "بوست عرضي 1200×630", w: 1200, h: 630 },
  { id: "a4", label: "A4 عمودي", w: 1240, h: 1754 },
  { id: "hd", label: "عرضي 1920×1080", w: 1920, h: 1080 },
];
const LOOKS = [
  ["none", "بدون"], ["grayscale", "أبيض وأسود"], ["sepia", "سيبيا"], ["vintage", "قديم"], ["kodachrome", "كوداكروم"],
  ["technicolor", "تكنيكولور"], ["polaroid", "بولارويد"], ["blackwhite", "تباين عالي"], ["invert", "عكس الألوان"],
];
const DEFAULT_ADJ = { brightness: 0, contrast: 0, saturation: 0, vibrance: 0, hue: 0, blur: 0, sharpen: 0, noise: 0, look: "none" };
const ADJ_SLIDERS = [
  ["brightness", "السطوع", -100, 100], ["contrast", "التباين", -100, 100], ["saturation", "التشبّع", -100, 100],
  ["vibrance", "الحيوية", -100, 100], ["hue", "درجة اللون", -180, 180], ["blur", "تمويه", 0, 100],
  ["sharpen", "حدّة", 0, 100], ["noise", "حُبيبات", 0, 100],
];

const kindName = (o) => o.name || ({ textbox: "نص", text: "ملصق", path: o.tsEraser ? "ممحاة" : "رسم", rect: "مستطيل", ellipse: "بيضاوي", line: "خط", image: "صورة", group: "ملصق" }[o.type] || "عنصر");
const hasErase = (o) => !!o?.clipPath?.tsErase;
const isImage = (o) => o instanceof FabricImage;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));

function buildFilters(a) {
  const f = [];
  if (a.brightness) f.push(new filters.Brightness({ brightness: a.brightness / 100 }));
  if (a.contrast) f.push(new filters.Contrast({ contrast: a.contrast / 100 }));
  if (a.saturation) f.push(new filters.Saturation({ saturation: a.saturation / 100 }));
  if (a.vibrance) f.push(new filters.Vibrance({ vibrance: a.vibrance / 100 }));
  if (a.hue) f.push(new filters.HueRotation({ rotation: a.hue / 180 }));
  if (a.blur) f.push(new filters.Blur({ blur: a.blur / 200 }));
  if (a.sharpen) {
    const k = a.sharpen / 100;
    f.push(new filters.Convolute({ matrix: [0, -k, 0, -k, 1 + 4 * k, -k, 0, -k, 0] }));
  }
  if (a.noise) f.push(new filters.Noise({ noise: a.noise * 3 }));
  const Look = { grayscale: filters.Grayscale, sepia: filters.Sepia, vintage: filters.Vintage, kodachrome: filters.Kodachrome,
    technicolor: filters.Technicolor, polaroid: filters.Polaroid, blackwhite: filters.BlackWhite, invert: filters.Invert }[a.look];
  if (Look) f.push(new Look());
  return f;
}

// أيقونات بسيطة للأدوات
const I = {
  select: <path d="M5 3l14 8-6 1.5L10 19z" />,
  hand: <path d="M8 11V5.5a1.5 1.5 0 013 0V10m0-1V4.5a1.5 1.5 0 013 0V10m0-.5V6a1.5 1.5 0 013 0v7c0 4-2.5 7-6.5 7S6 18 4.5 15L3 12.5a1.4 1.4 0 012.3-1.6L8 13" />,
  brush: <><path d="M14 4l6 6-8.5 8.5a3 3 0 01-4.2 0l-1.8-1.8a3 3 0 010-4.2z" /><path d="M5.5 18.5L3 21" /></>,
  eraser: <><path d="M16 4l5 5-10 10H6l-3-3z" /><path d="M10 10l5 5M6 19h14" /></>,
  crop: <path d="M6 2v14a2 2 0 002 2h14M2 6h14a2 2 0 012 2v14" />,
  picker: <><path d="M14 4l6 6M17 3.5a2.1 2.1 0 013 3L10 16.5 6 18l1.5-4z" /><path d="M5 19l-2 2" /></>,
  text: <path d="M5 5h14M12 5v14M9 19h6" />,
  rect: <rect x="4" y="6" width="16" height="12" rx="2" />,
  ellipse: <ellipse cx="12" cy="12" rx="9" ry="6.5" />,
  line: <path d="M5 19L19 5" />,
  image: <><rect x="3.5" y="4.5" width="17" height="15" rx="3" /><circle cx="9" cy="10" r="1.8" /><path d="M20 16l-4.5-4.5L7 19.5" /></>,
};
const Ico = ({ d, size = 20 }) => (
  <svg viewBox="0 0 24 24" width={size} height={size} aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">{d}</svg>
);

const MODES = [
  { id: "select", label: "تحريك وتحديد", key: "V" },
  { id: "hand", label: "تحريك اللوحة", key: "H" },
  { id: "brush", label: "فرشاة", key: "B" },
  { id: "eraser", label: "ممحاة", key: "E" },
  { id: "crop", label: "قص الصورة", key: "C" },
  { id: "picker", label: "قطّارة الألوان", key: "I" },
];

function Slider({ label, value, min, max, step = 1, onChange, onCommit, unit = "" }) {
  return (
    <label className="st-slider">
      <span><span>{label}</span><output>{value}{unit}</output></span>
      <input type="range" min={min} max={max} step={step} value={value}
        onChange={(e) => onChange(+e.target.value)} onPointerUp={onCommit} onKeyUp={onCommit} />
    </label>
  );
}

export default function Studio() {
  const el = useRef(null);
  const stageRef = useRef(null);
  const cv = useRef(null);
  const doc = useRef({ w: 1080, h: 1080 });
  const hist = useRef({ stack: [], idx: -1, lock: false });
  const zoomRef = useRef(1);
  const cropRef = useRef(null); // { rect, img, saved: [[obj, selectable, evented]] }
  const eraseTarget = useRef(null); // الطبقة اللي الممحاة شغالة عليها
  const adjFrame = useRef(0); // مؤقّت الفلاتر وانت بتسحب السلايدر
  const [stickerTab, setStickerTab] = useState("stickers");
  const [renaming, setRenaming] = useState(null);
  const [mode, setMode] = useState("select");
  const [color, setColor] = useState("#28356E");
  const [brush, setBrush] = useState({ size: 12, opacity: 100 });
  const [zoom, setZoom] = useState(1);
  const [, tick] = useState(0);
  const [aiPrompt, setAiPrompt] = useState("");
  const [aiBusy, setAiBusy] = useState(false);
  const [note, setNote] = useState("");
  const [from, setFrom] = useState(null); // جاي من الشات: { returnTo, cid }
  const [sending, setSending] = useState(false);
  const [dragOver, setDragOver] = useState(false);
  const refresh = useCallback(() => tick((n) => n + 1), []);
  // centerObject في fabric بيوسّط على اللوحة المعروضة (بعد الزوم)، مش على المستند. ده بيوسّط على المستند نفسه
  const centerInDoc = (o) => { o.setPositionByOrigin(new Point(doc.current.w / 2, doc.current.h / 2), "center", "center"); o.setCoords(); };
  const modeRef = useRef(mode);
  modeRef.current = mode;

  // ---------- التاريخ (تراجع وإعادة) ----------
  const snapshot = useCallback(() => {
    const h = hist.current;
    const c = cv.current;
    if (h.lock || !c || cropRef.current) return;
    const json = c.toObject(PROPS);
    json.objects = json.objects.filter((o) => o.name !== CROP);
    h.stack = h.stack.slice(0, h.idx + 1);
    h.stack.push(JSON.stringify({ json, w: doc.current.w, h: doc.current.h }));
    if (h.stack.length > 60) h.stack.shift();
    h.idx = h.stack.length - 1;
  }, []);

  // ---------- الزوم ومقاس المستند ----------
  const applyView = useCallback((z) => {
    const c = cv.current;
    z = clamp(z, 0.05, 8);
    zoomRef.current = z;
    c.setDimensions({ width: Math.round(doc.current.w * z), height: Math.round(doc.current.h * z) });
    c.setZoom(z);
    c.requestRenderAll();
    setZoom(z);
  }, []);
  const fit = useCallback(() => {
    const s = stageRef.current;
    if (!s) return;
    const z = Math.min((s.clientWidth - 48) / doc.current.w, (s.clientHeight - 48) / doc.current.h, 1);
    applyView(z > 0 ? z : 0.1);
  }, [applyView]);
  const setDocSize = useCallback((w, h) => {
    doc.current = { w: Math.round(clamp(w, 16, MAX_SIDE)), h: Math.round(clamp(h, 16, MAX_SIDE)) };
    fit();
    refresh();
  }, [fit, refresh]);

  const restore = useCallback(async (i) => {
    const h = hist.current;
    if (i < 0 || i >= h.stack.length) return;
    const snap = JSON.parse(h.stack[i]);
    h.lock = true;
    h.idx = i;
    const resized = snap.w !== doc.current.w || snap.h !== doc.current.h;
    doc.current = { w: snap.w, h: snap.h };
    await cv.current.loadFromJSON(snap.json);
    if (resized) fit(); else applyView(zoomRef.current); // المقاس اتغيّر: نظبط الزوم على المستند
    cv.current.requestRenderAll();
    h.lock = false;
    refresh();
  }, [applyView, fit, refresh]);

  // ---------- إضافة صور ----------
  const placeImage = useCallback(async (url, name) => {
    const c = cv.current;
    let img = await FabricImage.fromURL(url);
    // صور أكبر من 4096 بتتصغّر مرة واحدة: فلاتر WebGL حدها 4096، والذاكرة بتفضل معقولة
    const big = Math.max(img.width, img.height);
    if (big > MAX_SIDE) {
      const k = MAX_SIDE / big;
      const tmp = document.createElement("canvas");
      tmp.width = Math.round(img.width * k); tmp.height = Math.round(img.height * k);
      const g = tmp.getContext("2d");
      g.imageSmoothingQuality = "high";
      g.drawImage(img.getElement(), 0, 0, tmp.width, tmp.height);
      img = await FabricImage.fromURL(tmp.toDataURL("image/jpeg", 0.95));
    }
    img.set({ name: (name || "صورة").slice(0, 28) });
    // أول صورة في مستند فاضي: المستند ياخد مقاسها، زي فتح صورة في فوتوشوب
    if (c.getObjects().length === 0) {
      const s = Math.min(1, MAX_SIDE / Math.max(img.width, img.height));
      doc.current = { w: Math.round(img.width * s), h: Math.round(img.height * s) };
      img.scale(s);
      img.set({ left: 0, top: 0 });
      c.add(img);
      fit();
    } else {
      const s = Math.min(1, (doc.current.w * 0.8) / img.width, (doc.current.h * 0.8) / img.height);
      img.scale(s);
      c.add(img);
      centerInDoc(img);
    }
    c.setActiveObject(img);
    c.requestRenderAll();
    setMode("select");
  }, [fit]);
  const addFile = useCallback(async (file) => {
    if (!file || !file.type.startsWith("image/")) { setNote("الملف ده مش صورة."); return; }
    setNote("");
    await placeImage(URL.createObjectURL(file), file.name);
  }, [placeImage]);

  // ---------- تجهيز اللوحة ----------
  useEffect(() => {
    const c = new Canvas(el.current, { width: 600, height: 600, backgroundColor: "#ffffff", preserveObjectStacking: true });
    cv.current = c;
    fit();
    snapshot();
    const onChange = (e) => { if (e?.target?.name === CROP) return; snapshot(); refresh(); };
    ["object:added", "object:removed", "object:modified"].forEach((ev) => c.on(ev, onChange));
    ["selection:created", "selection:updated", "selection:cleared"].forEach((ev) => c.on(ev, refresh));
    c.on("path:created", ({ path }) => {
      if (modeRef.current !== "eraser") return;
      // الممحاة بتمسح من طبقة واحدة بس: الخط بيتحوّل لقناع جوه الطبقة نفسها (clipPath معكوس)،
      // فلو حرّكت الطبقة بعدين، الممسوح بيتحرك معاها
      const h = hist.current;
      h.lock = true;
      c.remove(path);
      h.lock = false;
      const t = eraseTarget.current;
      if (!t || !c.getObjects().includes(t)) { setNote("اختار من الطبقات الطبقة اللي عايز تمسح منها."); return; }
      const m = util.multiplyTransformMatrices(util.invertTransform(t.calcTransformMatrix()), path.calcTransformMatrix());
      util.applyTransformToObject(path, m);
      path.set({ stroke: "#000000", globalCompositeOperation: "source-over" });
      if (hasErase(t)) t.clipPath.add(path);
      else t.clipPath = new Group([path], { inverted: true, tsErase: true });
      t.set({ dirty: true });
      c.requestRenderAll();
      snapshot();
      refresh();
    });
    c.on("mouse:down", (opt) => {
      if (modeRef.current !== "picker") return;
      const p = c.getViewportPoint(opt.e);
      const r = c.getRetinaScaling();
      const [R, G, B, A] = c.getContext().getImageData(Math.round(p.x * r), Math.round(p.y * r), 1, 1).data;
      if (A === 0) return;
      setColor(`#${[R, G, B].map((v) => v.toString(16).padStart(2, "0")).join("")}`);
    });
    // زوم بـ Ctrl + عجلة الماوس
    const stage = stageRef.current;
    const onWheel = (e) => {
      if (!e.ctrlKey && !e.metaKey) return;
      e.preventDefault();
      applyView(zoomRef.current * (e.deltaY < 0 ? 1.1 : 1 / 1.1));
    };
    stage.addEventListener("wheel", onWheel, { passive: false });
    const onResize = () => fit();
    window.addEventListener("resize", onResize);
    const item = takeForStudio();
    if (item) {
      setFrom({ returnTo: item.returnTo, cid: item.cid });
      placeImage(item.url, "الصورة من الشات");
    }
    return () => { stage.removeEventListener("wheel", onWheel); window.removeEventListener("resize", onResize); c.dispose(); };
  }, []);

  // ---------- الأدوات ----------
  useEffect(() => {
    const c = cv.current;
    if (!c) return;
    if (mode !== "crop" && cropRef.current) cancelCrop();
    if (mode === "eraser") {
      const a = c.getActiveObject();
      if (a && a.name !== CROP) eraseTarget.current = a;
      if (!eraseTarget.current || !c.getObjects().includes(eraseTarget.current)) {
        eraseTarget.current = c.getObjects().filter((o) => o.name !== CROP).at(-1) || null; // آخر طبقة
      }
      c.discardActiveObject();
    }
    c.isDrawingMode = mode === "brush" || mode === "eraser";
    c.skipTargetFind = mode === "hand" || mode === "picker";
    c.selection = mode === "select";
    c.defaultCursor = mode === "hand" ? "grab" : mode === "picker" ? "crosshair" : "default";
    if (c.isDrawingMode) {
      const b = new PencilBrush(c);
      const alpha = Math.round((brush.opacity / 100) * 255).toString(16).padStart(2, "0");
      b.color = mode === "eraser" ? "rgba(190,190,190,0.85)" : `${color}${alpha}`; // الممحاة بتبان رمادي وانت بترسم
      b.width = brush.size;
      c.freeDrawingBrush = b;
    }
    if (mode === "crop" && !cropRef.current) startCrop();
  }, [mode, color, brush]);

  // سحب اللوحة بأداة اليد
  const pan = useRef(null);
  const onStageDown = (e) => {
    if (mode !== "hand") return;
    const s = stageRef.current;
    pan.current = { x: e.clientX, y: e.clientY, l: s.scrollLeft, t: s.scrollTop };
  };
  const onStageMove = (e) => {
    if (!pan.current) return;
    const s = stageRef.current;
    s.scrollLeft = pan.current.l - (e.clientX - pan.current.x);
    s.scrollTop = pan.current.t - (e.clientY - pan.current.y);
  };
  const onStageUp = () => { pan.current = null; };

  // ---------- القص ----------
  // القص بيشتغل في مساحة الصورة نفسها، فبيمشي مع الصور المتلفّة والمقلوبة
  function startCrop() {
    const c = cv.current;
    const img = c.getActiveObject();
    if (!isImage(img)) { setNote("حدد صورة الأول، وبعدين اختار القص."); setMode("select"); return; }
    setNote("حرّك وكبّر المربع على الجزء اللي عايزه، وبعدين اضغط «تطبيق القص».");
    const center = img.getCenterPoint();
    const rect = new Rect({
      left: center.x, top: center.y, originX: "center", originY: "center", angle: img.angle,
      width: img.width * img.scaleX, height: img.height * img.scaleY, fill: "rgba(255,255,255,0.12)",
      stroke: "#BB9593", strokeWidth: 2 / zoomRef.current, strokeDashArray: [8, 6], strokeUniform: true,
      cornerColor: "#BB9593", transparentCorners: false, lockRotation: true, name: CROP,
    });
    rect.setControlsVisibility({ mtr: false });
    const saved = c.getObjects().map((o) => [o, o.selectable, o.evented]);
    c.getObjects().forEach((o) => o.set({ selectable: false, evented: false }));
    cropRef.current = { rect, img, saved };
    c.add(rect);
    c.setActiveObject(rect);
    c.requestRenderAll();
    refresh();
  }
  function cancelCrop() {
    const c = cv.current;
    const cr = cropRef.current;
    if (!cr) return;
    cr.saved.forEach(([o, s, ev]) => o.set({ selectable: s, evented: ev }));
    cropRef.current = null;
    c.remove(cr.rect);
    c.setActiveObject(cr.img);
    c.requestRenderAll();
    setNote("");
    refresh();
  }
  const applyCrop = () => {
    const cr = cropRef.current;
    if (!cr) return;
    const { rect, img } = cr;
    // أركان المربع في إحداثيات الصورة (من غير دوران ولا تكبير ولا قلب) = بكسلات من الصورة الأصلية
    const inv = util.invertTransform(img.calcTransformMatrix());
    const pts = rect.getCoords().map((p) => util.transformPoint(p, inv));
    const hw = img.width / 2, hh = img.height / 2;
    const x1 = clamp(Math.min(...pts.map((p) => p.x)), -hw, hw), x2 = clamp(Math.max(...pts.map((p) => p.x)), -hw, hw);
    const y1 = clamp(Math.min(...pts.map((p) => p.y)), -hh, hh), y2 = clamp(Math.max(...pts.map((p) => p.y)), -hh, hh);
    if (x2 - x1 < 4 || y2 - y1 < 4) { setNote("المساحة صغيرة قوي، كبّر المربع."); return; }
    const newCenter = util.transformPoint(new Point((x1 + x2) / 2, (y1 + y2) / 2), img.calcTransformMatrix());
    cancelCrop();
    img.set({ cropX: img.cropX + x1 + hw, cropY: img.cropY + y1 + hh, width: x2 - x1, height: y2 - y1 });
    img.setPositionByOrigin(newCenter, "center", "center");
    img.setCoords();
    if (hasErase(img)) img.set({ dirty: true });
    cv.current.requestRenderAll();
    setMode("select");
    snapshot();
  };
  const cropDocToImage = () => {
    // المستند ياخد مقاس الصورة المحددة (زي Image › Trim)
    const c = cv.current;
    const img = c.getActiveObject();
    if (!img) return;
    const pts = img.getCoords();
    const x = Math.min(...pts.map((p) => p.x)), y = Math.min(...pts.map((p) => p.y));
    const w = Math.max(...pts.map((p) => p.x)) - x, h = Math.max(...pts.map((p) => p.y)) - y;
    c.getObjects().forEach((o) => { o.set({ left: o.left - x, top: o.top - y }); o.setCoords(); });
    setDocSize(w, h);
    snapshot();
  };

  // ---------- إضافة عناصر ----------
  const add = (o) => { const c = cv.current; c.add(o); centerInDoc(o); c.setActiveObject(o); c.requestRenderAll(); setMode("select"); };
  const unit = () => Math.max(doc.current.w, doc.current.h) / 1080;
  const addText = () => add(new Textbox("اكتب هنا", { fontFamily: "Cairo", fontSize: Math.round(64 * unit()), fill: color, width: doc.current.w * 0.6, textAlign: "center", direction: "rtl", name: "نص" }));
  const addRect = () => add(new Rect({ width: doc.current.w * 0.3, height: doc.current.h * 0.2, fill: color, rx: 16 * unit(), ry: 16 * unit(), name: "مستطيل" }));
  const addEllipse = () => add(new Ellipse({ rx: doc.current.w * 0.15, ry: doc.current.w * 0.1, fill: color, name: "بيضاوي" }));
  const addLine = () => add(new Line([0, 0, doc.current.w * 0.4, 0], { stroke: color, strokeWidth: 8 * unit(), strokeLineCap: "round", name: "خط" }));

  // ---------- إكسسوارات وملصقات: كل واحد طبقة لوحده ----------
  const placeSticker = (o, name, share = 0.28) => {
    const k = (Math.min(doc.current.w, doc.current.h) * share) / Math.max(o.width * (o.scaleX || 1), o.height * (o.scaleY || 1));
    o.scale((o.scaleX || 1) * k);
    o.set({ name });
    add(o);
  };
  const addSticker = async (st) => {
    const { objects, options } = await loadSVGFromString(st.svg);
    placeSticker(util.groupSVGElements(objects.filter(Boolean), options), st.name);
  };
  const addEmoji = (e) => placeSticker(new FabricText(e, { fontSize: 200, fontFamily: "'Segoe UI Emoji','Apple Color Emoji','Noto Color Emoji',sans-serif" }), `ملصق ${e}`, 0.22);
  const addFrame = (kind) => {
    const { w, h } = doc.current;
    const t = Math.round(Math.min(w, h) * (kind === "thick" ? 0.05 : 0.018));
    const inset = kind === "inset" ? Math.round(Math.min(w, h) * 0.04) : 0;
    const frame = new Rect({
      left: inset + t / 2, top: inset + t / 2, width: w - 2 * inset - t, height: h - 2 * inset - t, fill: "",
      stroke: color, strokeWidth: t, rx: kind === "round" ? t * 2 : 0, ry: kind === "round" ? t * 2 : 0, name: "إطار",
    });
    const c = cv.current;
    c.add(frame); c.setActiveObject(frame); c.requestRenderAll(); setMode("select");
  };

  // ---------- تعديل العنصر المحدد ----------
  const c = cv.current;
  const active = c?.getActiveObject();
  const target = active && active.name !== CROP ? active : null;
  const set = (props, commit = true) => { if (!target) return; target.set(props); target.setCoords(); c.requestRenderAll(); if (commit) snapshot(); refresh(); };
  // الدوران حوالين نص العنصر (زي فوتوشوب)، مش حوالين الركن
  const rotateTo = (angle, commit = true) => {
    if (!target) return;
    const center = target.getCenterPoint();
    target.set({ angle });
    target.setPositionByOrigin(center, "center", "center");
    set({}, commit);
  };
  const adjOf = (o) => ({ ...DEFAULT_ADJ, ...(o?.tsAdj || {}) });
  const setAdj = (patch, commit = false) => {
    if (!isImage(target)) return;
    const t = target;
    const a = { ...adjOf(t), ...patch };
    t.tsAdj = a;
    refresh();
    // فلتر تقيل على صورة 4096 بياخد لحد نص ثانية، فوانت بتسحب السلايدر على صورة كبيرة بنطبّق كل 150ms بس،
    // ولما تسيب السلايدر بنطبّق على طول بالجودة الكاملة
    const apply = () => {
      t.filters = buildFilters(t.tsAdj);
      t.applyFilters();
      c.requestRenderAll();
      if (commit) snapshot();
    };
    clearTimeout(adjFrame.current);
    if (commit) apply();
    else adjFrame.current = setTimeout(apply, t.width * t.height > 4e6 ? 150 : 16);
  };
  const remove = () => { c.getActiveObjects().forEach((o) => { if (!o.tsLocked) c.remove(o); }); c.discardActiveObject(); c.requestRenderAll(); };
  const duplicate = async () => {
    if (!target) return;
    const copy = await target.clone(PROPS);
    copy.set({ left: target.left + 24 * unit(), top: target.top + 24 * unit(), name: `${kindName(target)} نسخة` });
    c.add(copy); c.setActiveObject(copy); c.requestRenderAll();
  };
  const setLocked = (o, locked) => {
    o.set({ tsLocked: locked, lockMovementX: locked, lockMovementY: locked, lockScalingX: locked, lockScalingY: locked, lockRotation: locked, hasControls: !locked });
    c.requestRenderAll(); snapshot(); refresh();
  };
  const arrange = (how) => {
    if (!target) return;
    ({ front: () => c.bringObjectToFront(target), back: () => c.sendObjectToBack(target), up: () => c.bringObjectForward(target), down: () => c.sendObjectBackwards(target) })[how]();
    c.requestRenderAll(); snapshot(); refresh();
  };

  // ---------- AI ----------
  const runAi = async (payload) => {
    setAiBusy(true); setNote("");
    try {
      const d = await api("/images", { method: "POST", body: JSON.stringify(payload) });
      await placeImage(d.image, "صورة AI");
      setAiPrompt("");
    } catch (e) {
      setNote(e.message === "daily_image_limit" ? "وصلت لحد الصور النهارده، يتجدد بكرة." : e.message);
    }
    setAiBusy(false);
  };
  const aiGenerate = () => { if (aiPrompt.trim()) runAi({ prompt: aiPrompt.trim() }); };
  const aiEdit = () => {
    if (!isImage(target)) { setNote("حدد طبقة صورة الأول من الطبقات أو من اللوحة."); return; }
    if (aiPrompt.trim()) runAi({ prompt: aiPrompt.trim(), source_image: target.toDataURL({ format: "png" }) });
  };

  // ---------- تصدير وحفظ ----------
  const render = (format, quality) => {
    if (cropRef.current) cancelCrop();
    c.discardActiveObject(); c.requestRenderAll();
    return c.toDataURL({ format, quality, multiplier: 1 / zoomRef.current });
  };
  const download = (href, name) => { const a = document.createElement("a"); a.href = href; a.download = name; a.click(); };
  const exportImage = (format) => download(render(format, 0.92), `tagseed-design.${format === "jpeg" ? "jpg" : "png"}`);
  const saveProject = () => {
    const json = c.toObject(PROPS);
    json.objects = json.objects.filter((o) => o.name !== CROP);
    const blob = new Blob([JSON.stringify({ tagseed: 1, w: doc.current.w, h: doc.current.h, json })], { type: "application/json" });
    download(URL.createObjectURL(blob), "tagseed-project.json");
  };
  const openProject = async (file) => {
    if (!file) return;
    try {
      const data = JSON.parse(await file.text());
      const json = data.tagseed ? data.json : data; // ملفات المحرر القديم كانت اللوحة بس
      hist.current.lock = true;
      doc.current = data.tagseed ? { w: data.w, h: data.h } : { w: 640, h: 640 };
      await c.loadFromJSON(json);
      hist.current.lock = false;
      fit(); snapshot(); refresh();
    } catch { hist.current.lock = false; setNote("الملف ده مش مشروع Tagseed صالح."); }
  };
  const backToChat = async () => {
    setSending(true);
    try {
      // JPEG علشان الحجم يفضل صغير (الاستضافة بترفض الطلبات الكبيرة)
      const blob = await (await fetch(render("jpeg", 0.9))).blob();
      const att = await prepareFile(new File([blob], `tagseed-edit-${Date.now()}.jpg`, { type: "image/jpeg" }));
      sendToChat(from.returnTo, from.cid, att);
    } catch (e) {
      setNote(e.message || "تعذّر تجهيز الصورة للشات، جرّب تاني");
      setSending(false);
    }
  };

  // ---------- اختصارات الكيبورد ----------
  useEffect(() => {
    const onKey = (e) => {
      const t = e.target;
      if (t.closest?.("input, textarea, select") || cv.current?.getActiveObject()?.isEditing) return;
      const mod = e.ctrlKey || e.metaKey;
      const k = e.key.toLowerCase();
      if (mod && k === "z") { e.preventDefault(); restore(hist.current.idx + (e.shiftKey ? 1 : -1)); return; }
      if (mod && k === "y") { e.preventDefault(); restore(hist.current.idx + 1); return; }
      if (mod && (k === "j" || k === "d")) { e.preventDefault(); duplicate(); return; }
      if (mod && k === "s") { e.preventDefault(); saveProject(); return; }
      if (mod && (k === "=" || k === "+")) { e.preventDefault(); applyView(zoomRef.current * 1.25); return; }
      if (mod && k === "-") { e.preventDefault(); applyView(zoomRef.current / 1.25); return; }
      if (mod && k === "0") { e.preventDefault(); fit(); return; }
      if (mod) return;
      if (k === "delete" || k === "backspace") { e.preventDefault(); remove(); return; }
      if (k === "enter" && cropRef.current) { applyCrop(); return; }
      if (k === "escape") { if (cropRef.current) setMode("select"); else { cv.current.discardActiveObject(); cv.current.requestRenderAll(); } return; }
      if (k === "[") { setBrush((b) => ({ ...b, size: Math.max(1, b.size - 2) })); return; }
      if (k === "]") { setBrush((b) => ({ ...b, size: Math.min(300, b.size + 2) })); return; }
      const m = MODES.find((x) => x.key.toLowerCase() === k);
      if (m) setMode(m.id);
      else if (k === "t") addText();
    };
    // لصق صورة من الحافظة
    const onPaste = (e) => {
      if (e.target.closest?.("input, textarea")) return;
      const f = [...(e.clipboardData?.files || [])].find((x) => x.type.startsWith("image/"));
      if (f) { e.preventDefault(); addFile(f); }
    };
    window.addEventListener("keydown", onKey);
    window.addEventListener("paste", onPaste);
    return () => { window.removeEventListener("keydown", onKey); window.removeEventListener("paste", onPaste); };
  });

  const layers = c ? c.getObjects().filter((o) => o.name !== CROP).slice().reverse() : [];
  const pick = (o) => {
    if (cropRef.current) return;
    if (mode === "eraser") { eraseTarget.current = o; setNote(""); refresh(); return; }
    c.setActiveObject(o); c.requestRenderAll(); refresh();
  };
  const removeLayer = (o) => { if (o.tsLocked) return; c.remove(o); if (eraseTarget.current === o) eraseTarget.current = null; c.requestRenderAll(); };
  const unErase = (o) => { o.clipPath = undefined; o.set({ dirty: true }); c.requestRenderAll(); snapshot(); refresh(); };
  const rename = (o, name) => { const n = name.trim(); if (n) { o.set({ name: n.slice(0, 40) }); snapshot(); } setRenaming(null); refresh(); };
  const et = mode === "eraser" ? eraseTarget.current : null;
  const toggleVisible = (o) => { o.set({ visible: !o.visible }); if (!o.visible) c.discardActiveObject(); c.requestRenderAll(); snapshot(); refresh(); };
  const a = adjOf(target);
  const docBg = c?.backgroundColor || "";
  const h = hist.current;

  return (
    <div className="studio">
      <header className="s-top">
        <a className="s-back" href={from?.returnTo || "#/"}>{from ? "رجوع للشات" : "رجوع"}</a>
        <strong className="s-title">استوديو الصور</strong>
        <div className="s-actions">
          <button type="button" className="tool" onClick={() => restore(h.idx - 1)} disabled={h.idx <= 0} title="Ctrl+Z">تراجع</button>
          <button type="button" className="tool" onClick={() => restore(h.idx + 1)} disabled={h.idx >= h.stack.length - 1} title="Ctrl+Shift+Z">إعادة</button>
          <label className="tool">فتح مشروع<input hidden type="file" accept="application/json" onChange={(e) => { openProject(e.target.files[0]); e.target.value = ""; }} /></label>
          <button type="button" className="tool" onClick={saveProject} title="Ctrl+S">حفظ المشروع</button>
          <button type="button" className="tool" onClick={() => exportImage("jpeg")}>تصدير JPG</button>
          <button type="button" className="tool strong" onClick={() => exportImage("png")}>تصدير PNG</button>
          {from && (
            <button type="button" className="tool strong" onClick={backToChat} disabled={sending}>
              {sending ? "جاري التجهيز..." : "إرسال للشات"}
            </button>
          )}
          <ThemeToggle />
        </div>
      </header>

      <div className="s-body">
        <nav className="s-tools" aria-label="الأدوات">
          {MODES.map((m) => (
            <button key={m.id} type="button" className={mode === m.id ? "s-tool on" : "s-tool"} onClick={() => setMode(m.id)}
              aria-pressed={mode === m.id} title={`${m.label} (${m.key})`} aria-label={m.label}>
              <Ico d={I[m.id]} /><kbd>{m.key}</kbd>
            </button>
          ))}
          <span className="s-sep" aria-hidden="true" />
          <button type="button" className="s-tool" onClick={addText} title="نص (T)" aria-label="إضافة نص"><Ico d={I.text} /><kbd>T</kbd></button>
          <button type="button" className="s-tool" onClick={addRect} title="مستطيل" aria-label="إضافة مستطيل"><Ico d={I.rect} /></button>
          <button type="button" className="s-tool" onClick={addEllipse} title="بيضاوي" aria-label="إضافة شكل بيضاوي"><Ico d={I.ellipse} /></button>
          <button type="button" className="s-tool" onClick={addLine} title="خط" aria-label="إضافة خط"><Ico d={I.line} /></button>
          <label className="s-tool" title="إضافة صورة" aria-label="إضافة صورة"><Ico d={I.image} />
            <input hidden type="file" accept="image/*" onChange={(e) => { addFile(e.target.files[0]); e.target.value = ""; }} />
          </label>
          <span className="s-sep" aria-hidden="true" />
          <label className="s-color" title="اللون الحالي (القطّارة بتغيّره)">
            <input type="color" value={color} onChange={(e) => setColor(e.target.value)} aria-label="اللون الحالي" />
          </label>
        </nav>

        <div className="s-center">
          <div className={`s-stage ${mode === "hand" ? "panning" : ""} ${dragOver ? "drop" : ""}`} ref={stageRef}
            onPointerDown={onStageDown} onPointerMove={onStageMove} onPointerUp={onStageUp} onPointerLeave={onStageUp}
            onDragOver={(e) => { if (e.dataTransfer.types.includes("Files")) { e.preventDefault(); setDragOver(true); } }}
            onDragLeave={() => setDragOver(false)}
            onDrop={(e) => { e.preventDefault(); setDragOver(false); addFile(e.dataTransfer.files[0]); }}>
            <div className="s-canvas-wrap"><canvas ref={el} /></div>
          </div>
          <div className="s-status">
            <span dir="ltr">{doc.current.w} × {doc.current.h} px</span>
            {note && <span className="s-note" role="status">{note}</span>}
            <span className="s-zoom">
              <button type="button" onClick={() => applyView(zoom / 1.25)} aria-label="تصغير">−</button>
              <button type="button" onClick={fit} title="Ctrl+0">{Math.round(zoom * 100)}%</button>
              <button type="button" onClick={() => applyView(zoom * 1.25)} aria-label="تكبير">+</button>
            </span>
          </div>
        </div>

        <aside className="s-panel">
          {cropRef.current ? (
            <section className="s-sec">
              <h3>قص الصورة</h3>
              <p className="hint">حرّك المربع وغيّر مقاسه، وبعدين طبّق (Enter) أو الغِ (Esc).</p>
              <div className="s-row">
                <button type="button" className="tool strong" onClick={applyCrop}>تطبيق القص</button>
                <button type="button" className="tool" onClick={() => setMode("select")}>إلغاء</button>
              </div>
            </section>
          ) : (mode === "brush" || mode === "eraser") ? (
            <section className="s-sec">
              <h3>{mode === "brush" ? "الفرشاة" : "الممحاة"}</h3>
              <Slider label="الحجم" value={brush.size} min={1} max={300} onChange={(v) => setBrush({ ...brush, size: v })} unit="px" />
              {mode === "brush" && <Slider label="الشفافية" value={brush.opacity} min={5} max={100} onChange={(v) => setBrush({ ...brush, opacity: v })} unit="%" />}
              {mode === "eraser" ? (
                <>
                  <p className="s-target">بتمسح من: <strong>{et ? kindName(et) : "مفيش طبقة محددة"}</strong></p>
                  <p className="hint">الممحاة بتمسح من الطبقة دي بس، والباقي ما بيتأثرش. غيّر الطبقة من قايمة الطبقات تحت. [ و ] بيغيّروا الحجم.</p>
                  {et && hasErase(et) && <button type="button" className="tool" onClick={() => unErase(et)}>رجّع الممسوح من الطبقة دي</button>}
                </>
              ) : <p className="hint">غيّر اللون من الدايرة جنب الأدوات، أو خده من الصورة بالقطّارة (I). [ و ] بيغيّروا الحجم. الرسم بيتعمل طبقة جديدة.</p>}
            </section>
          ) : target ? (
            <>
              <section className="s-sec">
                <h3>{kindName(target)}</h3>
                <Slider label="الشفافية" value={Math.round((target.opacity ?? 1) * 100)} min={0} max={100} unit="%"
                  onChange={(v) => set({ opacity: v / 100 }, false)} onCommit={snapshot} />
                <Slider label="الدوران" value={Math.round(target.angle || 0)} min={-180} max={180} unit="°"
                  onChange={(v) => rotateTo(v, false)} onCommit={snapshot} />
                <div className="s-grid">
                  <button type="button" className="tool" onClick={() => rotateTo((((target.angle || 0) + 90 + 180) % 360) - 180)}>لف 90°</button>
                  <button type="button" className="tool" onClick={() => set({ flipX: !target.flipX })}>قلب أفقي</button>
                  <button type="button" className="tool" onClick={() => set({ flipY: !target.flipY })}>قلب رأسي</button>
                  <button type="button" className="tool" onClick={() => { centerInDoc(target); c.requestRenderAll(); snapshot(); }}>توسيط</button>
                  <button type="button" className="tool" onClick={duplicate} title="Ctrl+J">نسخة</button>
                  <button type="button" className="tool" onClick={() => setLocked(target, !target.tsLocked)}>{target.tsLocked ? "فك القفل" : "قفل"}</button>
                  <button type="button" className="tool" onClick={() => arrange("front")}>للمقدمة</button>
                  <button type="button" className="tool" onClick={() => arrange("back")}>للخلفية</button>
                  <button type="button" className="tool danger" onClick={remove} disabled={target.tsLocked} title="Delete">حذف</button>
                </div>
                {hasErase(target) && <button type="button" className="tool" onClick={() => unErase(target)}>رجّع الجزء الممسوح</button>}
              </section>

              {target.type === "textbox" && (
                <section className="s-sec">
                  <h3>النص</h3>
                  <Slider label="حجم الخط" value={Math.round(target.fontSize)} min={8} max={400} onChange={(v) => set({ fontSize: v }, false)} onCommit={snapshot} />
                  <div className="s-row">
                    <label className="s-swatch">اللون<input type="color" value={target.fill} onChange={(e) => set({ fill: e.target.value })} /></label>
                    <button type="button" className={target.fontWeight === "bold" ? "tool on" : "tool"} onClick={() => set({ fontWeight: target.fontWeight === "bold" ? "normal" : "bold" })}>عريض</button>
                    <button type="button" className={target.fontStyle === "italic" ? "tool on" : "tool"} onClick={() => set({ fontStyle: target.fontStyle === "italic" ? "normal" : "italic" })}>مائل</button>
                  </div>
                  <div className="s-row">
                    {[["right", "يمين"], ["center", "وسط"], ["left", "شمال"]].map(([v, l]) => (
                      <button key={v} type="button" className={target.textAlign === v ? "tool on" : "tool"} onClick={() => set({ textAlign: v })}>{l}</button>
                    ))}
                  </div>
                  <p className="hint">دبل كليك على النص علشان تكتب فيه.</p>
                </section>
              )}

              {["rect", "ellipse", "line", "path"].includes(target.type) && !target.tsEraser && (
                <section className="s-sec">
                  <h3>الشكل</h3>
                  <div className="s-row">
                    {target.type !== "line" && target.type !== "path" && (
                      <label className="s-swatch">التعبئة<input type="color" value={typeof target.fill === "string" && target.fill.startsWith("#") ? target.fill.slice(0, 7) : "#000000"} onChange={(e) => set({ fill: e.target.value })} /></label>
                    )}
                    <label className="s-swatch">الحدود<input type="color" value={typeof target.stroke === "string" && target.stroke.startsWith("#") ? target.stroke.slice(0, 7) : "#000000"} onChange={(e) => set({ stroke: e.target.value, strokeWidth: target.strokeWidth || 4 })} /></label>
                  </div>
                  <Slider label="سُمك الحدود" value={Math.round(target.strokeWidth || 0)} min={0} max={80} onChange={(v) => set({ stroke: target.stroke || color, strokeWidth: v }, false)} onCommit={snapshot} />
                  {target.type === "rect" && (
                    <Slider label="استدارة الأركان" value={Math.round(target.rx || 0)} min={0} max={Math.round(Math.min(target.width, target.height) / 2)}
                      onChange={(v) => set({ rx: v, ry: v }, false)} onCommit={snapshot} />
                  )}
                </section>
              )}

              {isImage(target) && (
                <section className="s-sec">
                  <h3>تعديل الصورة</h3>
                  <div className="s-row">
                    <button type="button" className="tool" onClick={() => setMode("crop")} title="C">قص</button>
                    <button type="button" className="tool" onClick={cropDocToImage}>المستند على مقاس الصورة</button>
                  </div>
                  {ADJ_SLIDERS.map(([k, l, min, max]) => (
                    <Slider key={k} label={l} value={a[k]} min={min} max={max} onChange={(v) => setAdj({ [k]: v })} onCommit={() => setAdj({}, true)} />
                  ))}
                  <h4>لوك جاهز</h4>
                  <div className="s-looks">
                    {LOOKS.map(([id, l]) => (
                      <button key={id} type="button" className={a.look === id ? "tool on" : "tool"} onClick={() => setAdj({ look: id }, true)}>{l}</button>
                    ))}
                  </div>
                  <button type="button" className="tool" onClick={() => setAdj({ ...DEFAULT_ADJ }, true)}>رجّع الصورة لأصلها</button>
                </section>
              )}
            </>
          ) : (
            <section className="s-sec">
              <h3>المستند</h3>
              <div className="s-row">
                <label className="s-num">العرض<input type="number" min="16" max={MAX_SIDE} value={doc.current.w} onChange={(e) => setDocSize(+e.target.value || 16, doc.current.h)} onBlur={snapshot} /></label>
                <label className="s-num">الارتفاع<input type="number" min="16" max={MAX_SIDE} value={doc.current.h} onChange={(e) => setDocSize(doc.current.w, +e.target.value || 16)} onBlur={snapshot} /></label>
              </div>
              <div className="s-looks">
                {PRESET_SIZES.map((p) => <button key={p.id} type="button" className="tool" onClick={() => { setDocSize(p.w, p.h); snapshot(); }}>{p.label}</button>)}
              </div>
              <div className="s-row">
                <label className="s-swatch">الخلفية<input type="color" value={docBg.startsWith("#") ? docBg.slice(0, 7) : "#ffffff"} onChange={(e) => { c.backgroundColor = e.target.value; c.requestRenderAll(); refresh(); }} onBlur={snapshot} /></label>
                <button type="button" className={docBg ? "tool" : "tool on"} onClick={() => { c.backgroundColor = ""; c.requestRenderAll(); snapshot(); refresh(); }}>شفافة</button>
              </div>
              <p className="hint">اسحب صورة على اللوحة، أو الصقها بـ Ctrl+V. أول صورة في مستند فاضي بتاخد المستند على مقاسها.</p>
            </section>
          )}

          <section className="s-sec">
            <h3>إكسسوارات وملصقات</h3>
            <div className="s-tabs" role="tablist">
              {[["stickers", "رسومات"], ["emoji", "إيموجي"], ["frames", "إطارات"]].map(([id, l]) => (
                <button key={id} type="button" role="tab" aria-selected={stickerTab === id} className={stickerTab === id ? "on" : ""} onClick={() => setStickerTab(id)}>{l}</button>
              ))}
            </div>
            {stickerTab === "stickers" && (
              <div className="s-stickers">
                {STICKERS.map((st) => (
                  <button key={st.id} type="button" title={st.name} aria-label={`إضافة ${st.name}`} onClick={() => addSticker(st)}
                    dangerouslySetInnerHTML={{ __html: st.svg }} />
                ))}
              </div>
            )}
            {stickerTab === "emoji" && (
              <div className="s-stickers emoji">
                {EMOJI.map((e) => <button key={e} type="button" aria-label={`إضافة ${e}`} onClick={() => addEmoji(e)}>{e}</button>)}
              </div>
            )}
            {stickerTab === "frames" && (
              <div className="s-looks">
                {[["thin", "إطار رفيع"], ["thick", "إطار عريض"], ["round", "أركان مدورة"], ["inset", "إطار داخلي"]].map(([k, l]) => (
                  <button key={k} type="button" className="tool" onClick={() => addFrame(k)}>{l}</button>
                ))}
              </div>
            )}
            <p className="hint">كل إضافة طبقة لوحدها: حرّكها وكبّرها ولفّها من اللوحة. الإطارات بتاخد اللون الحالي، وعندك صور PNG شفافة؟ ضيفها من زرار الصورة.</p>
          </section>

          <section className="s-sec">
            <h3>الطبقات <span className="s-count">{layers.length}</span></h3>
            <div className="layers">
              {layers.length === 0 && <p className="hint">ارفع صورة أو أضف عنصرًا للبدء.</p>}
              {layers.map((o, i) => (
                <div key={i} className={`layer ${o === target ? "on" : ""} ${o === et ? "erase" : ""} ${o.visible ? "" : "hidden"}`}>
                  {renaming === o ? (
                    <input className="l-rename" autoFocus defaultValue={kindName(o)} aria-label="اسم الطبقة"
                      onBlur={(e) => rename(o, e.target.value)}
                      onKeyDown={(e) => { if (e.key === "Enter") rename(o, e.target.value); if (e.key === "Escape") setRenaming(null); }} />
                  ) : (
                    <button type="button" className="l-name" onClick={() => pick(o)} onDoubleClick={() => setRenaming(o)} title="دبل كليك لتغيير الاسم">
                      {kindName(o)}{hasErase(o) ? " ✎" : ""}
                    </button>
                  )}
                  <button type="button" aria-label={o.visible ? "إخفاء الطبقة" : "إظهار الطبقة"} title={o.visible ? "إخفاء" : "إظهار"} onClick={() => toggleVisible(o)}>{o.visible ? "👁" : "—"}</button>
                  <button type="button" aria-label={o.tsLocked ? "فك قفل الطبقة" : "قفل الطبقة"} title={o.tsLocked ? "فك القفل" : "قفل"} onClick={() => setLocked(o, !o.tsLocked)}>{o.tsLocked ? "🔒" : "🔓"}</button>
                  <button type="button" aria-label="للأمام" onClick={() => { c.bringObjectForward(o); c.requestRenderAll(); snapshot(); refresh(); }}>↑</button>
                  <button type="button" aria-label="للخلف" onClick={() => { c.sendObjectBackwards(o); c.requestRenderAll(); snapshot(); refresh(); }}>↓</button>
                  <button type="button" aria-label="حذف الطبقة" onClick={() => removeLayer(o)} disabled={o.tsLocked}>✕</button>
                </div>
              ))}
            </div>
            <p className="hint">فوق = قدّام. دبل كليك على الاسم علشان تغيّره.</p>
          </section>

          <section className="s-sec">
            <h3>الذكاء الاصطناعي</h3>
            <div className="ai-box">
              <label htmlFor="aiPrompt">وصف الصورة أو التعديل</label>
              <textarea id="aiPrompt" rows={3} value={aiPrompt} onChange={(e) => setAiPrompt(e.target.value)}
                placeholder="مثال: فستان سهرة أخضر زمردي من الستان" />
              <button type="button" className="tool strong" disabled={aiBusy || !aiPrompt.trim()} onClick={aiGenerate}>
                {aiBusy ? "جاري التنفيذ..." : "ولّد صورة جديدة"}
              </button>
              <button type="button" className="tool" disabled={aiBusy || !aiPrompt.trim()} onClick={aiEdit}>عدّل الصورة المحددة</button>
            </div>
          </section>
        </aside>
      </div>
    </div>
  );
}
