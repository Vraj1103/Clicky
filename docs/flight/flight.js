const $ = (selector) => document.querySelector(selector);
const data = JSON.parse($("#data").textContent);
const live = document.body.dataset.live === "yes";
const panel = $("#panel"),
  clip = $("#clip"),
  still = $("#still"),
  stage = $("#stage");
const input = $("#prompt"),
  send = $("#send"),
  conversation = $("#conversation");
const messages = $("#messages"),
  suggestions = $("#suggestions"),
  statusLine = $("#status");
const first = data.context[0];
const examples = [first, data.context[1], data.pointing, data.context[2]];
const inputImage = $("#context-input");
const originalStatus = statusLine.textContent;
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
let run = 0,
  pending,
  timer,
  playingDemo = false,
  replaying = false,
  last = -1,
  draft = "";
function el(tag, name, text) {
  const node = document.createElement(tag);
  node.className = name;
  if (text !== undefined) node.textContent = text;
  return node;
}
function icon(id) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  const use = document.createElementNS(svg.namespaceURI, "use");
  use.setAttribute("href", "#" + id);
  svg.append(use);
  if (id === "art-fin") svg.classList.add("fin");
  svg.setAttribute("aria-hidden", "true");
  return svg;
}
function source(youtube) {
  clip.pause();
  $("iframe")?.remove();
  $("#local").setAttribute("aria-pressed", String(!youtube));
  $("#youtube").setAttribute("aria-pressed", String(youtube));
  $("#play-clip").hidden = youtube;
  $(".time-track").hidden = youtube;
  stage.classList.remove("playing", "paused");
  $("#demo span").textContent = youtube ? "Show example" : playingDemo ? "Stop demo" : "Play demo";
  clip.hidden = youtube;
  still.hidden = youtube;
  if (youtube) {
    const frame = document.createElement("iframe");
    frame.src = "https://www.youtube-nocookie.com/embed/RrkH0jfX-4Y?start=258&end=269&playsinline=1&rel=0";
    frame.title = "Shuttle Endeavour’s Last Flight Was 10 Years Ago on YouTube";
    frame.allow = "encrypted-media; picture-in-picture; fullscreen";
    frame.referrerPolicy = "strict-origin-when-cross-origin";
    stage.append(frame);
    statusLine.textContent =
      "YouTube player · Questions use the saved 4:24 frame. If playback is unavailable, choose NASA clip.";
    $("#timecode").textContent = "Source · YouTube";
  } else {
    $("#timecode").textContent = "4:24 / 5:02";
    $("#progress").style.width = "87.4%";
    statusLine.textContent = originalStatus;
  }
}
function freeze() {
  if ($("iframe")) return;
  clip.pause();
  still.hidden = false;
  stage.classList.remove("playing");
  stage.classList.add("paused");
  $("#timecode").textContent = "4:24 / 5:02";
  $("#progress").style.width = "87.4%";
}
async function play(fromStart = false) {
  if ($("iframe")) source(false);
  if (fromStart || !still.hidden || clip.ended) clip.currentTime = 0;
  still.hidden = true;
  try {
    await clip.play();
    if (clip.paused) return;
    stage.classList.add("playing");
    stage.classList.remove("paused");
  } catch {
    if ($("iframe") || !still.hidden) return;
    freeze();
    statusLine.textContent =
      "The clip could not play here. The saved 4:24 frame and question examples still work.";
  }
}
clip.ontimeupdate = () => {
  if (!still.hidden || $("iframe")) return;
  const seconds = 258 + clip.currentTime;
  $("#timecode").textContent = "4:" + String(Math.floor(seconds % 60)).padStart(2, "0") + " / 5:02";
  $("#progress").style.width = (100 * seconds) / 302 + "%";
  if (playingDemo && clip.currentTime >= 6) freeze();
};
clip.onended = () => {
  stage.classList.remove("playing");
  stage.classList.add("paused");
};
$("#play-clip").onclick = () => {
  if (playingDemo) endGuide();
  if (clip.paused) play();
  else {
    clip.pause();
    stage.classList.remove("playing");
    stage.classList.add("paused");
  }
};
function changeSource(youtube) {
  if (playingDemo) endGuide();
  if (youtube !== Boolean($("iframe"))) source(youtube);
}
$("#youtube").onclick = () => changeSource(true);
$("#local").onclick = () => changeSource(false);

function promptState() {
  const label = pending ? "Stop waiting" : live || playingDemo ? "Send question" : "Replay question";
  send.title = label;
  send.setAttribute("aria-label", label);
  $("#send use").setAttribute("href", pending ? "#stop" : live || playingDemo ? "#go" : "#again");
  send.disabled = playingDemo || replaying || (!pending && live && !input.value.trim());
  $("#mode").textContent = live ? "Live questions on" : "Recorded replies";
  $("#mode").classList.toggle("live", live);
  $("#demo").disabled = !!pending;
  $("#new").disabled = !!pending;
  input.readOnly = !live || !!pending || playingDemo || replaying;
}
function cancelRun() {
  run++;
  pending?.abort();
  pending = null;
  clearInterval(timer);
  if (playingDemo || replaying) input.value = draft;
  playingDemo = false;
  replaying = false;
  $("#demo span").textContent = $("iframe") ? "Show example" : "Play demo";
  promptState();
}
function show() {
  panel.hidden = false;
  $("#show").hidden = true;
  if (panel.classList.contains("floating")) position(box());
}
function options(exclude) {
  suggestions.replaceChildren();
  if (live) suggestions.append(el("div", "example-label", "Recorded examples"));
  for (const [i, item] of examples.entries()) {
    if (exclude === i) continue;
    const b = el(
      "button",
      "option",
      item === data.pointing ? "Show me the shuttle on the frame" : item.question,
    );
    b.append(icon("external"));
    b.onclick = () => askSaved(i);
    suggestions.append(b);
  }
}
// Normalized coordinates refer to the entire 960 × 737 input. Only its top
// 960 × 540 region is the video frame. Never draw on playback or a YouTube iframe.
function placeSpot(spot, point, top) {
  spot.style.left = point.x / 10 + "%";
  spot.style.top = top + "%";
  spot.classList.toggle("to-left", point.x > 560);
  spot.classList.toggle("below", top < 27);
  spot.dataset.label = point.label || "Model marker";
  spot.setAttribute("aria-label", spot.dataset.label);
  spot.hidden = false;
}
function markInput(marks) {
  const mark = marks?.find(
    (m) =>
      m.screen === 1 &&
      ["note", "point"].includes(m.type) &&
      [m.x, m.y].every((n) => Number.isFinite(n) && n >= 0 && n <= 1000),
  );
  if (!mark) return;
  const y = (mark.y / 10) * (inputImage.naturalHeight / still.naturalHeight);
  if (y >= 0 && y <= 100) placeSpot($("#on-frame"), mark, y);
  const inspect = el("button", "inspect", "See the model marker");
  inspect.prepend(icon("image"));
  inspect.onclick = () => {
    $("#marked-input img").src = inputImage.src;
    placeSpot($("#on-input"), mark, mark.y / 10);
    $("#marker-detail").textContent =
      "Model " +
      mark.type +
      " at (" +
      mark.x +
      ", " +
      mark.y +
      ") on the 0–1000 image grid. This is the unadjusted location from the model.";
    $("#target").showModal();
  };
  messages.append(inspect);
}
$("#close-target").onclick = () => $("#target").close();

function chat(question, answer, kind = "Recorded reply", waiting = false) {
  $("#on-frame").hidden = true;
  messages.replaceChildren(el("div", "bubble", question));
  const who = el("div", "who");
  who.append(icon("art-fin"), document.createTextNode("Cuefin"), el("span", "", kind));
  messages.append(who, el("div", waiting ? "waiting" : "answer", answer));
  conversation.scrollTop = 0;
}
function idle() {
  $("#on-frame").hidden = true;
  cancelRun();
  show();
  messages.replaceChildren(
    el("div", "welcome", live ? "Ask about the jet at 4:24" : "Choose a question about the jet"),
  );
  options(-1);
  input.value = "";
  promptState();
  if (live) input.focus();
  statusLine.textContent = $("iframe")
    ? "Questions use the saved 4:24 frame and NASA description."
    : originalStatus;
}
function complete(i) {
  const item = examples[i];
  chat(item.question, item.response.answer);
  markInput(item.response.marks);
  last = i;
  options(i);
  cancelRun();
}
function endGuide() {
  complete(last >= 0 ? last : 0);
  statusLine.textContent = originalStatus;
}
function askSaved(i) {
  cancelRun();
  show();
  freeze();
  const id = run;
  replaying = true;
  draft = input.value;
  input.value = "";
  promptState();
  chat(examples[i].question, "Reading the selected frame…", "Replay", true);
  suggestions.replaceChildren();
  statusLine.textContent =
    "Recorded Qwen3-VL answer · Timing shortened · Frame, title and NASA description at 4:24";
  if (reduced.matches) complete(i);
  else
    setTimeout(() => {
      if (run === id) complete(i);
    }, 740);
}
async function askLive() {
  const question = input.value.trim().replace(/[\r\n\u0085\u2028\u2029]+/g, " ");
  if (!live || pending || !question || playingDemo) return;
  cancelRun();
  freeze();
  show();
  const id = run,
    started = performance.now();
  pending = new AbortController();
  draft = question;
  input.value = "";
  input.readOnly = true;
  promptState();
  suggestions.replaceChildren();
  chat(question, "Reading the selected frame…", "Live request", true);
  statusLine.textContent =
    "Live question · Swift client and local Qwen3-VL · The first answer can take over a minute.";
  timer = setInterval(() => {
    const spin = $(".waiting");
    if (spin) spin.textContent = "Thinking · " + Math.floor((performance.now() - started) / 1000) + "s";
  }, 1000);
  try {
    const response = await fetch("/api/flight", {
      method: "POST",
      credentials: "same-origin",
      redirect: "error",
      headers: { "Content-Type": "application/json", "X-Cuefin-Demo": "1" },
      body: JSON.stringify({ question }),
      signal: pending.signal,
    });
    if (!response.ok) throw Error(String(response.status));
    const result = await response.json();
    if (id !== run) return;
    if (typeof result.answer !== "string" || !result.answer.trim()) throw Error("Invalid reply");
    chat(question, result.answer, "Live reply");
    markInput(result.marks);
    options(-1);
    statusLine.textContent =
      "Answered in " +
      ((performance.now() - started) / 1000).toFixed(1) +
      " seconds · Check the reply against NASA’s source.";
  } catch (error) {
    if (id !== run) return;
    const reason =
      error.message === "429"
        ? "The model is answering another request. Try again shortly."
        : "The live model could not finish this request. Try a shorter question or choose a recorded example.";
    chat(question, reason, "No answer");
    input.value = question;
    options(-1);
    statusLine.textContent = "Your draft is preserved.";
  } finally {
    if (id === run) cancelRun();
  }
}
function stopLive() {
  if (!pending) return;
  cancelRun();
  input.value = draft;
  promptState();
  chat(draft, "You stopped waiting for this reply. The local model may need a moment to finish.", "Stopped");
  options(-1);
  statusLine.textContent = "Your draft is preserved.";
}
function submit() {
  if (playingDemo || replaying) return;
  if (pending) stopLive();
  else if (live) askLive();
  else askSaved(Math.max(0, last));
}
input.placeholder = live
  ? "Ask your own question about 4:24…"
  : "Choose an example above or replay the question";
if (live)
  $("#tip span").textContent =
    "Drag the title to move. Resize from the lower-right corner. Your question and the saved NASA image go to the local model in this workspace.";
input.oninput = promptState;
input.onkeydown = (e) => {
  if (e.key === "Enter" && !e.shiftKey && !e.isComposing && !pending) {
    e.preventDefault();
    submit();
  }
};
$("#question").onsubmit = (e) => {
  e.preventDefault();
  submit();
};
$("#new").onclick = idle;
$("#hide").onclick = () => {
  panel.hidden = true;
  $("#show").hidden = false;
};
$("#show").onclick = show;
$("#demo").onclick = async () => {
  if (playingDemo) {
    freeze();
    endGuide();
    return;
  }
  if ($("iframe")) {
    askSaved(0);
    return;
  }
  cancelRun();
  show();
  const id = run;
  draft = input.value;
  $("#on-frame").hidden = true;
  playingDemo = true;
  input.value = "";
  $("#demo span").textContent = "Stop demo";
  promptState();
  messages.replaceChildren(el("div", "welcome", "Ask about this flight"));
  suggestions.replaceChildren();
  source(false);
  statusLine.textContent =
    "Guided replay · The clip will pause at 4:24. Recorded replies play at a faster pace.";
  await play(true);
  if (id !== run) return;
  const tick = () => {
    if (id !== run) return;
    const elapsed = performance.now() - start;
    const n = reduced.matches ? first.question.length : Math.max(0, Math.floor((elapsed - 850) / 74));
    input.value = first.question.slice(0, n);
    if (elapsed < 6100) {
      requestAnimationFrame(tick);
      return;
    }
    freeze();
    input.value = "";
    chat(first.question, "Reading the selected frame…", "Replay", true);
    if (innerWidth <= 910)
      panel.scrollIntoView({ behavior: reduced.matches ? "instant" : "smooth", block: "center" });
    setTimeout(() => {
      if (id !== run) return;
      complete(0);
      statusLine.textContent =
        "Recorded Qwen3-VL answer · Timing shortened · Frame, title and NASA description at 4:24";
    }, 1300);
  };
  const start = performance.now();
  requestAnimationFrame(tick);
};

let pointer, remember;
const box = () => {
  const r = panel.getBoundingClientRect();
  return { x: r.x, y: r.y, w: r.width, h: r.height };
};
function position({ x, y, w, h }) {
  w = clamp(w, Math.min(365, innerWidth - 16), innerWidth - 16);
  h = clamp(h, Math.min(390, innerHeight - 16), innerHeight - 16);
  x = clamp(x, 8, innerWidth - w - 8);
  y = clamp(y, 8, innerHeight - h - 8);
  panel.classList.add("floating");
  Object.assign(panel.style, { width: w + "px", height: h + "px", left: x + "px", top: y + "px" });
  $("#tip").hidden = true;
}
function reset() {
  show();
  panel.classList.remove("floating", "dragging");
  panel.removeAttribute("style");
  $("#tip").hidden = false;
  remember = null;
}
for (const target of [$("#drag"), $("#grip")]) {
  target.onpointerdown = (e) => {
    if (e.button !== 0 || e.target.closest("button")) return;
    pointer = { id: e.pointerId, x: e.clientX, y: e.clientY, rect: box() };
    target.setPointerCapture(e.pointerId);
    e.preventDefault();
  };
  target.onpointermove = (e) => {
    if (pointer?.id !== e.pointerId) return;
    const dx = e.clientX - pointer.x,
      dy = e.clientY - pointer.y;
    if (Math.abs(dx) + Math.abs(dy) < 2) return;
    panel.classList.add("dragging");
    const orig = pointer.rect;
    if (target.id === "grip") {
      position({
        ...orig,
        w: Math.min(innerWidth - orig.x - 8, orig.w + dx),
        h: Math.min(innerHeight - orig.y - 8, orig.h + dy),
      });
    } else position({ ...orig, x: orig.x + dx, y: orig.y + dy });
    remember = null;
  };
  target.onlostpointercapture = () => {
    pointer = null;
    panel.classList.remove("dragging");
  };
}
function expand() {
  if (remember) {
    if (remember.auto) reset();
    else position(remember);
    remember = null;
    return;
  }
  const r = box();
  remember = { ...r, auto: !panel.classList.contains("floating") };
  position({ x: r.x - 240, y: r.y - 60, w: Math.max(r.w, 645), h: Math.max(r.h, 735) });
}
$("#drag").onkeydown = (e) => {
  if (e.target !== e.currentTarget || !["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown"].includes(e.key))
    return;
  e.preventDefault();
  const dx = e.key === "ArrowRight" ? 12 : e.key === "ArrowLeft" ? -12 : 0;
  const dy = e.key === "ArrowDown" ? 12 : e.key === "ArrowUp" ? -12 : 0;
  const r = box();
  position(e.shiftKey ? { ...r, w: r.w + dx, h: r.h + dy } : { ...r, x: r.x + dx, y: r.y + dy });
  remember = null;
};
$("#reset").onclick = reset;
$("#bigger").onclick = expand;
$("#drag").ondblclick = (e) => {
  if (!e.target.closest("button")) expand();
};
window.onresize = () => {
  if (panel.classList.contains("floating") && !panel.hidden) position(box());
};
const flightExplanation = $("#details .note").textContent.trim();
function compare(direction) {
  $("#purpose").setAttribute("aria-pressed", String(!direction));
  $("#direction").setAttribute("aria-pressed", String(direction));
  const question = direction ? data.direction.question : data.frameOnly.question;
  $("#same").textContent = "Same question · “" + question + "”";
  $("#wrong").textContent = direction ? data.direction.frameOnly.answer : data.frameOnly.response.answer;
  $("#full").textContent = direction ? data.direction.context.answer : data.context.at(-1).response.answer;
  $("#frame-outcome").textContent = direction ? "Correct direction" : "Incorrect launch claim";
  $("#context-outcome").textContent = direction ? "Incorrect direction" : "Correct destination";
  $("#frame-outcome").classList.toggle("error", !direction);
  $("#context-outcome").classList.toggle("error", direction);
  $("#details .note").textContent = direction
    ? "The 747’s nose faces the left edge of the picture. Qwen got this detail right with the frame alone. Adding the title and description changed its answer to the wrong direction. Check visual claims against the frame."
    : flightExplanation;
}
$("#purpose").onclick = () => compare(false);
$("#direction").onclick = () => compare(true);
compare(false);
$("#frame").onclick = $("#compare").onclick = () => {
  $("#details").showModal();
};
$("#dismiss").onclick = () => $("#details").close();
$("#walkthrough").onclick = async () => {
  if (playingDemo) endGuide();
  if (!$("iframe")) {
    clip.pause();
    stage.classList.remove("playing");
    stage.classList.add("paused");
  }
  $("#movie").showModal();
  const movie = $("#replay");
  movie.currentTime = 0;
  try {
    await movie.play();
  } catch {
    /* Keep the native play button available. */
  }
};
$("#close-movie").onclick = () => $("#movie").close();
$("#movie").onclose = () => $("#replay").pause();
document.addEventListener("keydown", (e) => {
  if (e.key !== "Escape" || $("dialog[open]")) return;
  if (pending) stopLive();
  else if (playingDemo) {
    freeze();
    endGuide();
  }
});
complete(0);
