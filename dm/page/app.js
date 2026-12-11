const $ = (id) => document.getElementById(id);

const model = $("model");
const modelNote = $("model-note");
let chips = [];
let token = "";
let runtime = null;
let canPull = true;

async function call(path, body) {
  const init = body === undefined ? {} : {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  };
  const res = await fetch(path, init);
  const data = await res.json();
  if (!res.ok) {
    throw new Error(data.error || ("Call failed: " + res.status));
  }
  return data;
}

// --- the model chooser ---

function fillModels(options, pick) {
  model.innerHTML = "";
  chips = options;
  options.forEach((option) => {
    const item = document.createElement("option");
    item.value = option.tag;
    item.textContent = option.label + " - " + option.file_gb + " GB download, " +
      option.memory_gb + " GB memory" + (option.fits ? "" : " (too big for this PC)");
    model.appendChild(item);
  });
  if (pick) {
    model.value = pick.tag;
  }
  showModelNote();
}

function showModelNote() {
  const chosen = chips.find((option) => option.tag === model.value);
  if (!chosen) {
    modelNote.textContent = "";
    return;
  }
  modelNote.textContent = (chosen.fits ? "Fits this PC. " : "Too big for this PC. ") +
    chosen.note + " Speed: about " + chosen.tokens_s + " tokens/s, " +
    chosen.words_min + " words/min. Rough estimate." +
    (chosen.pull ? "" : " Ollama cannot download this file: it comes in two parts. Use llama.cpp for it, or pick Gemma 4 or qwen3:4b.");
  canPull = Boolean(chosen.pull);
  updateButtons();
}

async function loadSpecs() {
  try {
    const data = await call("/specs");
    const s = data.specs;
    const card = s.gpu ? s.gpu + " (" + (s.vram_gb || 0) + " GB video memory)" : "no NVIDIA card found";
    $("specs-line").textContent = "Video card: " + card + ". System memory: " + s.ram_gb +
      " GB. Free disk: " + s.free_disk_gb + " GB.";
    $("suggest-line").textContent = "Suggested model: " + data.suggestion.label +
      ". Download " + data.suggestion.file_gb + " GB, needs about " +
      data.suggestion.memory_gb + " GB of memory. " + data.suggestion.note;
    fillModels(data.options || [], data.suggestion);
  } catch (err) {
    $("specs-line").textContent = "Cannot read this PC: " + err;
  }
}

// --- the runtime ---

function setupJob() {
  return (runtime && runtime.install) || {};
}

function modelJob() {
  return (runtime && runtime.download) || {};
}

function ollamaRunning() {
  return Boolean(runtime && runtime.ollama);
}

function ollamaFound() {
  return Boolean(runtime && runtime.found);
}

function updateButtons() {
  $("get-ollama").disabled = ollamaFound() || setupJob().state === "running";
  $("start-ollama").disabled = ollamaRunning() || !ollamaFound();
  $("get-model").disabled = !ollamaRunning() || !canPull;
}

function paintRuntime() {
  if (!runtime) {
    return;
  }
  const setup = setupJob();
  if (ollamaRunning()) {
    const models = runtime.models.length ? runtime.models.join(", ") : "none yet";
    $("runtime-line").textContent = "Ollama is running. Model files: " + models;
  } else if (setup.state === "running") {
    $("runtime-line").textContent = "Getting Ollama: " + setup.percent + "% (" +
      setup.done_gb + " of " + setup.total_gb + " GB)";
  } else if (setup.state === "failed") {
    $("runtime-line").textContent = "Getting Ollama failed: " + setup.error;
  } else if (ollamaFound()) {
    $("runtime-line").textContent = "Ollama is installed at " + runtime.path +
      ". Press Start Ollama.";
  } else {
    $("runtime-line").textContent = "Ollama is not here yet. Press Get Ollama (about " +
      (runtime.download_gb || 1.7) + " GB).";
  }

  const job = modelJob();
  if (job.state === "running") {
    $("runtime-note").textContent = "Downloading " + job.tag + ": " + job.percent + "% (" +
      job.done_gb + " of " + job.total_gb + " GB) " + (job.status || "");
  } else if (job.state === "done") {
    $("runtime-note").textContent = job.tag + " is ready. The game uses it on the next Proceed.";
  } else if (job.state === "failed") {
    $("runtime-note").textContent = "Download failed: " + job.error;
  }
  updateButtons();
}

async function loadRuntime() {
  try {
    runtime = await call("/runtime");
    paintRuntime();
  } catch (err) {
    $("runtime-line").textContent = "Cannot read the runtime: " + err;
  }
}

// --- the room ---

function render(data) {
  const r = data.room;
  $("room-code").textContent = "code " + r.code;
  $("story").textContent = r.story;
  $("story").scrollTop = $("story").scrollHeight;

  $("player-list").innerHTML = "";
  r.players.forEach((player) => {
    const item = document.createElement("li");
    item.textContent = player.name + (player.host ? " (host)" : "") +
      (player.ready ? " - ready" : " - waiting");
    $("player-list").appendChild(item);
  });

  const ready = r.players.filter((player) => player.ready).length;
  $("game-status").textContent = ready + " of " + r.seats + " ready. Turn " + r.turn +
    ". Model: " + (r.model || "none") + (r.live ? " (live)" : " (fake)");
  $("proceed").hidden = !data.you.host;
  $("use-model").hidden = !data.you.host;
  $("game-panel").hidden = false;
  $("start-panel").hidden = true;
  $("pc-panel").hidden = !data.you.host;
  $("model-panel").hidden = !data.you.host;
  $("runtime-panel").hidden = !data.you.host;
}

// One timer does the room and the downloads.
async function tick() {
  if (token) {
    try {
      render(await call("/state", { token }));
    } catch (err) {
      $("game-status").textContent = err.message;
    }
  }
  if (setupJob().state === "running" || modelJob().state === "running") {
    await loadRuntime();
  }
}

// --- the buttons ---

function showTab(host) {
  $("host-form").hidden = !host;
  $("join-form").hidden = host;
  $("tab-host").classList.toggle("on", host);
  $("tab-join").classList.toggle("on", !host);
  $("start-status").textContent = "";
}

$("tab-host").onclick = () => showTab(true);
$("tab-join").onclick = () => showTab(false);

$("host-go").onclick = async () => {
  try {
    const data = await call("/host", {
      name: $("host-name").value,
      seats: Number($("seats").value),
      model: model.value,
    });
    token = data.token;
    $("join-url").textContent = "Others open " + data.url + " and join with code " +
      data.room.code + ".";
    render(data);
    loadRuntime();
  } catch (err) {
    $("start-status").textContent = err.message;
  }
};

$("join-go").onclick = async () => {
  try {
    const data = await call("/join", {
      code: $("join-code").value.trim(),
      name: $("join-name").value,
    });
    token = data.token;
    $("join-url").textContent = "You joined room " + data.room.code + ".";
    render(data);
  } catch (err) {
    $("start-status").textContent = err.message;
  }
};

$("send-action").onclick = async () => {
  try {
    render(await call("/action", { token, action: $("my-action").value }));
    $("my-action").value = "";
  } catch (err) {
    $("game-status").textContent = err.message;
  }
};

$("proceed").onclick = async () => {
  try {
    render(await call("/proceed", { token }));
  } catch (err) {
    $("game-status").textContent = err.message;
  }
};

$("use-model").onclick = async () => {
  try {
    render(await call("/model", { token, model: model.value }));
  } catch (err) {
    $("game-status").textContent = err.message;
  }
};

$("get-ollama").onclick = async () => {
  $("runtime-note").textContent = "Looking for the newest Ollama release...";
  try {
    runtime = (await call("/setup", { action: "install" })).runtime;
    paintRuntime();
  } catch (err) {
    $("runtime-note").textContent = err.message;
  }
};

$("start-ollama").onclick = async () => {
  $("runtime-note").textContent = "Starting Ollama...";
  try {
    runtime = (await call("/setup", { action: "start" })).runtime;
    paintRuntime();
  } catch (err) {
    $("runtime-note").textContent = err.message;
  }
};

$("get-model").onclick = async () => {
  $("runtime-note").textContent = "Starting the download of " + model.value + "...";
  try {
    runtime = runtime || {};
    runtime.download = (await call("/pull", { tag: model.value })).download;
    paintRuntime();
  } catch (err) {
    $("runtime-note").textContent = err.message;
  }
};

model.addEventListener("change", showModelNote);
model.addEventListener("input", showModelNote);
loadSpecs();
loadRuntime();
setInterval(tick, 1500);
