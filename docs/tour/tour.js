const $ = (sel) => document.querySelector(sel);
const picks = Array.from(document.querySelectorAll(".pick"));
const frames = [$("#current").getAttribute("src"), "@@modelpic@@", "@@voicepic@@", "@@review@@", "@@dark@@"];
const descriptions = [
  "Native SwiftUI render with a sample document and response.",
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
    steps: [
      { title: "Find the export menu", caption: "Start in the toolbar. Open the Export menu in the top-right corner.", target: [495, 87, 150, 47] },
      { title: "Choose PDF", caption: "Pick PDF if you want the layout to look the same on another computer.", target: [482, 163, 169, 46] },
      { title: "Confirm the download", caption: "The summary is ready. Select Download to save your copy.", target: [473, 264, 160, 49] },
    ],
  },
  concept: {
    name: "How a retry works",
    steps: [
      { title: "The first attempt", caption: "A worker takes a job from the queue and calls a service.", flow: ["Queue", "Worker", "Service"], focus: 2 },
      { title: "A temporary failure", caption: "If the service is temporarily unavailable, wait before putting the job back in the queue.", flow: ["Failure", "Wait", "Requeue"], focus: 2 },
      { title: "Avoid a double write", caption: "Carry the same operation key on the retry so the service can recognize work it already finished.", flow: ["Retry", "Same key", "One write"], focus: 2 },
    ],
  },
};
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
    d, pathLength: 1, class: "visual-line", fill: "none", stroke: "#9af2cf",
    "stroke-width": 3, "stroke-linecap": "round", "stroke-linejoin": "round",
    ...(arrow ? { "marker-end": "url(#demo-tip)" } : {}),
  });
}
let visualScene = "guide";
let visualStep = 0;
let visualTimer = null;
let visualPlaying = false;
let visualPaused = false;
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
  $("#visual-play").textContent = visualPlaying ? "Pause" : visualPaused ? "Resume" : visualStep === 0 ? "Play" : "Replay";

  if (step.target) {
    visualRect(visualBase, 30, 38, 660, 284, "#1a2740", { stroke: "#40587d", rx: 16 });
    visualText(visualBase, "Atlas / Project notes", 62, 117, 20);
    visualRect(visualBase, 503, 90, 132, 38, "#324d75");
    visualText(visualBase, "Export  ▾", 537, 115, 17);
    visualText(visualBase, "Project summary", 62, 182, 23);
    [262, 228, 246].forEach((width, i) => visualRect(visualBase, 63, 205 + i * 23, width, 7, "#3f557a"));
    if (visualStep === 1) {
      visualRect(visualBase, 472, 141, 188, 109, "#283e5d");
      visualRect(visualBase, 489, 170, 156, 32, "#3d5c81");
      visualText(visualBase, "PDF document", 506, 192, 17);
      visualText(visualBase, "Plain text", 506, 225, 16, { class: "visual-sub" });
    } else if (visualStep === 2) {
      visualRect(visualBase, 458, 218, 208, 96, "#293e60");
      visualText(visualBase, "Project summary.pdf", 478, 248, 16);
      visualRect(visualBase, 479, 272, 147, 34, "#3d5c81");
      visualText(visualBase, "Download", 508, 296, 17);
    }
    const [x, y, w, h] = step.target;
    const ring = visualRect(visualOverlay, x, y, w, h, "none", { pathLength: 1, class: "visual-line", stroke: "#9af2cf", "stroke-width": 3 });
    ring.setAttribute("data-anchor", "sample-target");
    const noteY = visualStep === 2 ? 278 : 157;
    const arrowFrom = visualStep === 2 ? 406 : 427;
    visualLine(visualOverlay, "M " + arrowFrom + " " + (noteY + 3) + " Q 462 " + (noteY + 3) + " " + (x - 9) + " " + (y + h / 2), true);
    visualText(visualOverlay, ["Start here", "Keep the layout", "Save the file"][visualStep], arrowFrom - 9, noteY, 17, {
      "text-anchor": "end", class: "visual-note visual-accent",
    });
  } else {
    visualText(visualBase, "RETRY / A BACKEND PATTERN", 40, 77, 16, { class: "visual-sub", "letter-spacing": 2 });
    const xs = [40, 278, 516];
    step.flow.forEach((label, i) => {
      const focused = i + 1 === step.focus;
      const box = visualRect(visualBase, xs[i], 132, 164, 101, focused ? "#254b44" : "#22334f", { stroke: focused ? "#9af2cf" : "#54719e", "stroke-width": focused ? 2 : 1, rx: 15 });
      if (focused) box.setAttribute("data-focus", "true");
      visualText(visualBase, "0" + (i + 1), xs[i] + 16, 159, 13, { class: "visual-sub" });
      visualText(visualBase, label, xs[i] + 82, 192, 23, { "text-anchor": "middle" });
      if (i < xs.length - 1) visualLine(visualOverlay, "M " + (xs[i] + 172) + " 182 H " + (xs[i + 1] - 10), true);
    });
    visualText(visualOverlay, ["Pass the job to the service", "Back off, then try again", "Deduplicate at the destination"][visualStep],
      360, 287, 18, { class: "visual-note visual-accent", "text-anchor": "middle" });
  }
}
function stopVisual() {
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
    visualStep += delta;
    renderVisual(true);
  };
}
renderVisual(false);
