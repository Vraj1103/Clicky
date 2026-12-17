const $ = (sel) => document.querySelector(sel);
const picks = Array.from(document.querySelectorAll(".pick"));
const frames = [$("#current").getAttribute("src"), "@@lesson@@", "@@modelpic@@", "@@voicepic@@", "@@review@@", "@@dark@@"];
const descriptions = [
  "Native SwiftUI render with a sample document and response.",
  "Native Explain mode with a three-step example about a camera.",
  "Native model settings with endpoint, API key and streaming controls.",
  "Native voice preferences, including device and service options.",
  "Native approval panel. The document and proposed click are examples.",
  "Native dark-mode chat with sample text and suggested follow-ups.",
];
let selected = 0;
function show(i) {
  selected = (i + frames.length) % frames.length;
  const img = $("#current");
  img.src = frames[selected];
  img.classList.toggle("panel", selected !== 0);
  img.alt = descriptions[selected];
  $("#caption").textContent = img.alt;
  $("#num").textContent = selected + 1 + " / " + frames.length;
  picks.forEach((button, n) => {
    button.classList.toggle("active", n === selected);
    button.setAttribute("aria-pressed", n === selected ? "true" : "false");
  });
}
picks.forEach((button, n) => button.addEventListener("click", () => show(n)));
$("#previous").onclick = () => show(selected - 1);
$("#next-screen").onclick = () => show(selected + 1);
show(0);
const modal = $("#light");
$("#enlarge").onclick = () => {
  $("#large").src = frames[selected];
  $("#large").alt = descriptions[selected];
  $("#light-name").textContent = picks[selected].querySelector(".txt").firstChild.textContent.trim();
  modal.showModal();
};
$("#dismiss").onclick = () => modal.close();
modal.addEventListener("click", (e) => {
  if (e.target === modal) modal.close();
});
document.addEventListener("keydown", (e) => {
  if (
    e.altKey ||
    e.shiftKey ||
    e.metaKey ||
    e.ctrlKey ||
    modal.open ||
    e.target.closest("#visual-tour") ||
    $("#tour").getBoundingClientRect().top > innerHeight / 2 ||
    $("#tour").getBoundingClientRect().bottom < 110
  )
    return;
  if (e.key === "ArrowRight" || e.key === "ArrowLeft") {
    e.preventDefault();
    show(selected + (e.key === "ArrowRight" ? 1 : -1));
  }
});

const measure = $("#measurement");
const original = JSON.parse($("#evidence").textContent);
const defaultSource = $("#source").textContent;
const defaultExplanation = $("#explanation").textContent;
const file = $("#result");
let loadId = 0;

// The same unmarked 960 x 704 fixture and 21 pixel radius as scripts/check-point.py.
function present(report, custom) {
  if (typeof report?.answer !== "string" || !Array.isArray(report.marks)) {
    throw new Error("Expected cuefin-probe output");
  }
  const target = report.marks.find((m) => m?.type === "point" && m.screen === 1);
  if (!target || ![target.x, target.y].every((v) => Number.isFinite(v) && v >= 0 && v <= 1000)) {
    throw new Error("No point on image 1");
  }
  const json = JSON.stringify(report, null, 2);
  const px = (target.x * 960) / 1000;
  const py = (target.y * 704) / 1000;
  const delta = Math.hypot(px - 679, py - 92);
  const inside = delta <= 21;
  $("#source").textContent = custom ? "Local vision test / Imported result" : defaultSource;
  $("#explanation").textContent = custom
    ? "This comparison assumes your model received the unmarked document shown here."
    : defaultExplanation;
  const answer = report.answer.length > 400 ? report.answer.slice(0, 400) + "…" : report.answer;
  $("#spoken").textContent = answer ? "“" + answer + "”" : "The model returned a point without an answer.";
  $("#point").textContent = px.toFixed(1) + ", " + py.toFixed(1) + " px";
  const unit = document.createElement("span");
  unit.textContent = "pixels";
  $("#dist").replaceChildren(delta.toFixed(1) + " ", unit);
  $("#verdict").textContent =
    (inside
      ? "The 21-pixel ring encloses the center of Share."
      : "The center of Share is outside the 21-pixel ring.") +
    (custom
      ? " The score uses the first point on image 1."
      : " Both streamed and plain JSON responses returned the same coordinates.") +
    " This measures one test image. Results vary by model and screen.";
  $("#record").textContent = json;
  $("#source-link").hidden = custom;
  $("#restore").hidden = !custom;
  $("#feedback").hidden = true;
  measure.classList.toggle("custom", custom);
  measure.style.setProperty("--x", target.x / 10 + "%");
  measure.style.setProperty("--y", target.y / 10 + "%");
  mark(true, custom);
}

$("#load").onclick = () => file.click();
file.onchange = async () => {
  const selected = file.files[0];
  if (!selected) return;
  file.value = "";
  const id = ++loadId;
  try {
    if (selected.size > 256 * 1024) throw new Error("File too large");
    const content = await selected.text();
    if (id !== loadId) return;
    present(JSON.parse(content), true);
  } catch {
    if (id !== loadId) return;
    $("#feedback").textContent =
      "Could not read this result. Choose a probe JSON file up to 256 KB with a point on image 1. The previous result is still shown.";
    $("#feedback").hidden = false;
  }
};
$("#restore").onclick = () => {
  ++loadId;
  present(original, false);
};
present(original, false);

function mark(visible, animate) {
  measure.classList.remove("play");
  measure.classList.toggle("marked", visible);
  $("#toggle").textContent = visible ? "Show original image" : "Show model point";
  if (visible && animate) {
    void measure.offsetWidth;
    measure.classList.add("play");
  }
}
$("#replay").onclick = () => mark(true, true);
$("#toggle").onclick = () => mark(!measure.classList.contains("marked"), false);
$("#copy").onclick = async () => {
  const commands = $("#commands"),
    label = $("#copy span");
  try {
    await navigator.clipboard.writeText(commands.textContent);
    label.textContent = "Copied";
  } catch (e) {
    const range = document.createRange();
    range.selectNodeContents(commands);
    const sel = window.getSelection();
    sel.removeAllRanges();
    sel.addRange(range);
    label.textContent = "Selected";
  }
  setTimeout(() => (label.textContent = "Copy"), 2100);
};

// Preset storyboard examples. Build SVG nodes from bounded data; never inject markup.
const storyScenes = {
  guide: {
    name: "Export a document",
    question: "How do I save my notes as a PDF?",
    steps: [
      { title: "Open the Export menu", caption: "Click Export in the top-right corner of your trip notes.", target: [458, 26, 121, 46] },
      { title: "Choose PDF", caption: "Pick PDF if you want the layout to look the same on another computer.", target: [359, 84, 210, 50] },
      { title: "Confirm the download", caption: "The summary is ready. Select Download to save your copy.", target: [400, 221, 142, 51] },
    ],
  },
  concept: {
    name: "How a retry works",
    question: "How do retries work?",
    steps: [
      { title: "The first attempt", caption: "A worker takes a job from the queue and calls a service.", flow: ["Queue", "Worker", "Service"], focus: 2 },
      { title: "A temporary failure", caption: "If the service is down, wait before returning the job to the queue.", flow: ["Failure", "Wait", "Requeue"], focus: 2 },
      { title: "Avoid a double write", caption: "Reuse the same key so the service can recognize a completed job.", flow: ["Retry", "Same key", "One write"], focus: 2 },
    ],
  },
};
const demoTarget = $("#demo-target");
const visualBase = $("#visual-base");
const visualOverlay = $("#visual-overlay");
const svgNS = "http://www.w3.org/2000/svg";
function visualNode(parent, tag, attributes, content) {
  const element = document.createElementNS(svgNS, tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
  if (content !== undefined) element.textContent = content;
  parent.append(element);
  return element;
}
function visualRect(parent, x, y, width, height, fill, extra = {}) {
  return visualNode(parent, "rect", { x, y, width, height, rx: 9, fill, ...extra });
}
function visualText(parent, text, x, y, size, extra = {}) {
  return visualNode(parent, "text", { x, y, "font-size": size, ...extra }, text);
}
function visualLine(parent, d, arrow = false) {
  return visualNode(parent, "path", {
    d, pathLength: 1, class: "visual-line", fill: "none", stroke: "#215dfa",
    "stroke-width": 3, "stroke-linecap": "round", "stroke-linejoin": "round",
    ...(arrow ? { "marker-end": "url(#demo-tip)" } : {}),
  });
}
let visualScene = "guide";
let visualStep = 0;
let visualTimer = null;
let visualPlaying = false;
let visualPaused = false;
let guideComplete = false;
function renderVisual(animate) {
  const scene = storyScenes[visualScene];
  const step = scene.steps[visualStep];
  visualBase.replaceChildren();
  visualOverlay.replaceChildren();
  visualOverlay.classList.toggle("visual-reveal", animate);
  $("#visual-alt").textContent = scene.name + " · " + step.title;
  $("#visual-index").textContent = "Step " + (visualStep + 1) + " / " + scene.steps.length;
  $("#visual-label").textContent = step.title;
  $("#visual-caption").textContent = step.caption;
  $("#visual-prev").disabled = visualStep === 0;
  $("#visual-next").disabled = visualStep === scene.steps.length - 1;
  $("#visual-play").classList.toggle("playing", visualPlaying);
  $("#visual-play").textContent = visualPlaying ? "Pause" : visualPaused ? "Resume" : visualStep === 0 ? "Play" : "Replay";

  $("#question").textContent = scene.question;
  demoTarget.hidden = !step.target || guideComplete;
  if (step.target) {
    // The document, menu and confirmation sheet are illustrations. The tour never opens a file.
    visualRect(visualBase, 20, 20, 578, 374, "#fff", { rx: 19 });
    ["#ff6158", "#ffbc31", "#2dc948"].forEach((fill, i) =>
      visualNode(visualBase, "circle", { cx: 47 + 19 * i, cy: 49, r: 6, fill }));
    visualText(visualBase, "Trip notes", 309, 54, 16, { "text-anchor": "middle" });
    visualNode(visualBase, "path", { d: "M20 78H598", stroke: "#e3e7ef" });
    visualRect(visualBase, 464, 32, 109, 34, "#edf2fb");
    visualText(visualBase, "Export", 480, 55, 16);
    visualNode(visualBase, "path", { d: "M545 47l6 6 6-6", stroke: "#3b4257", "stroke-width": 2, fill: "none" });
    visualText(visualBase, "Big Sur weekend", 52, 128, 30, { "letter-spacing": -1, "font-weight": 700 });
    visualNode(visualBase, "use", { href: "#travel-map" });
    visualNode(visualBase, "circle", { cx: 64, cy: 349, r: 10, fill: "#2165f8" });
    visualNode(visualBase, "path", { d: "M59 349l4 4 6-8", stroke: "white", "stroke-width": 2, fill: "none" });
    visualText(visualBase, "Plan the coastal drive", 86, 355, 17);
    if (visualStep > 0) {
      const sheet = visualNode(visualBase, "g", { class: "demo-sheet" });
      if (visualStep === 1) {
        visualRect(sheet, 352, 76, 224, 117, "#fff", { stroke: "#e4e9f1", rx: 13 });
        visualRect(sheet, 363, 88, 202, 42, "#edf3ff");
        visualText(sheet, "PDF document", 382, 115, 18);
        visualText(sheet, "Plain text", 382, 164, 18, { class: "visual-sub" });
      } else {
        visualRect(sheet, 280, 155, 285, 140, "#fff", { stroke: "#e4e9f1", rx: 16 });
        visualText(sheet, "Big Sur weekend.pdf", 306, 197, 19);
        if (!guideComplete) {
          visualRect(sheet, 406, 227, 130, 39, "#edf3ff");
          visualText(sheet, "Download", 425, 253, 18);
        }
      }
    }
    if (guideComplete) {
      visualText(visualOverlay, "✓  Demo complete", 416, 255, 16, { "text-anchor": "middle" });
      $("#visual-label").textContent = "You found the download button";
      $("#visual-caption").textContent = "That’s the last step. This example doesn’t save a real file.";
      return;
    }
    const [x, y, w, h] = step.target;
    const targetName = ["Export", "PDF document", "Download"][visualStep];
    demoTarget.setAttribute("aria-label", targetName + " in the sample document");
    const { width, height } = $("#visual-stage").viewBox.baseVal;
    Object.assign(demoTarget.style, {
      left: ((x + w / 2) / width) * 100 + "%", top: ((y + h / 2) / height) * 100 + "%",
      width: (w / width) * 100 + "%", height: (h / height) * 100 + "%",
    });
    visualRect(visualOverlay, x, y, w, h, "none", {
      pathLength: 1, class: "visual-line", "data-anchor": "sample-target",
      stroke: "#215dfa", "stroke-width": 3.4, rx: 13,
    });
    const label = ["Start here", "Choose PDF", "Save here"][visualStep];
    const noteX = [390, 296, 270][visualStep], noteY = [109, 173, 295][visualStep];
    const note = visualNode(visualOverlay, "g", { class: "visual-note" });
    visualRect(note, noteX - 66, noteY - 18, 132, 36, "#215dfa", { rx: 18, stroke: "#fff", "stroke-width": 2 });
    visualText(note, label, noteX, noteY + 6, 17, { "text-anchor": "middle", class: "visual-accent" });
    visualLine(visualOverlay, `M${noteX} ${noteY - 20} Q${noteX + 5} ${y + h / 2} ${x - 9} ${y + h / 2}`, true);
    visualNode(visualOverlay, "use", { href: "#art-fin", x: x + w - 21, y: y + h - 10, width: 56, height: 56, class: "demo-fin" });
  } else {
    visualRect(visualBase, 20, 20, 578, 374, "#fff", { rx: 19 });
    visualRect(visualBase, 20, 20, 578, 374, "url(#demo-dots)", { rx: 19 });
    visualNode(visualBase, "use", { href: "#art-fin", x: 48, y: 43, width: 32, height: 32 });
    visualText(visualBase, "Cuefin", 86, 67, 19);
    visualText(visualBase, "Step " + (visualStep + 1) + " of 3", 558, 67, 16, { class: "visual-sub", "text-anchor": "end" });
    visualText(visualBase, "How a retry works", 52, 131, 30);
    const xs = [50, 237, 424];
    step.flow.forEach((label, i) => {
      const focused = i + 1 === step.focus;
      const box = visualRect(visualBase, xs[i], 166, 145, 96, ["#e8f2ff", "#f0e8ff", "#d3f5ed"][i], {
        stroke: ["#518fe1", "#935edb", "#40ad9e"][i], "stroke-width": focused ? 3 : 1, rx: 15,
      });
      if (focused) box.setAttribute("data-focus", "true");
      visualText(visualBase, "0" + (i + 1), xs[i] + 13, 192, 14, { class: "visual-sub" });
      visualText(visualBase, label, xs[i] + 72, 228, 22, { "text-anchor": "middle" });
      if (i < xs.length - 1) visualLine(visualOverlay, "M " + (xs[i] + 154) + " 214 h 22", true);
    });
    visualText(visualOverlay, ["Pass the job to the service", "Wait before trying again", "Write the result just once"][visualStep],
      309, 328, 21, { class: "visual-note", "text-anchor": "middle" });
  }
}
demoTarget.onclick = () => {
  stopVisual();
  if (visualStep === storyScenes.guide.steps.length - 1) guideComplete = true;
  else visualStep++;
  renderVisual(true);
  if (guideComplete) $("#visual-play").focus({ preventScroll: true });
};
function stopVisual() {
  guideComplete = false;
  window.clearTimeout(visualTimer);
  visualTimer = null;
  visualPlaying = false;
  visualPaused = false;
}
function scheduleVisual() {
  visualTimer = window.setTimeout(() => {
    const last = storyScenes[visualScene].steps.length - 1;
    if (visualStep < last) {
      visualStep++;
      renderVisual(true);
      scheduleVisual();
    } else {
      stopVisual();
      renderVisual(false);
    }
  }, 3400);
}
document.querySelectorAll("[data-story]").forEach((button) => {
  button.addEventListener("click", () => {
    stopVisual();
    visualScene = button.dataset.story;
    visualStep = 0;
    document.querySelectorAll("[data-story]").forEach((other) => other.setAttribute("aria-pressed", String(other === button)));
    renderVisual(false);
  });
});
$("#visual-play").onclick = () => {
  if (visualPlaying) {
    stopVisual();
    visualPaused = true;
    renderVisual(false);
    return;
  }
  guideComplete = false;
  const resuming = visualPaused;
  visualPlaying = true;
  visualPaused = false;
  if (!resuming) visualStep = 0;
  renderVisual(!resuming);
  scheduleVisual();
};
for (const [selector, delta] of [["#visual-prev", -1], ["#visual-next", 1]]) {
  $(selector).onclick = () => {
    stopVisual();
    visualStep = Math.max(0, Math.min(storyScenes[visualScene].steps.length - 1, visualStep + delta));
    renderVisual(true);
  };
}
renderVisual(false);
