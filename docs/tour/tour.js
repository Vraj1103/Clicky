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
