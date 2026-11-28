"use strict";

const $ = (id) => document.getElementById(id);
const stage = $("stage");
const artwork = stage.querySelector(".artwork");
const thumbnail = document.querySelector(".asset-thumb");
const video = $("video");
const modeButtons = [...document.querySelectorAll("[data-mode][aria-pressed]")];
const shotButtons = [...document.querySelectorAll("[data-beat]")];
const defaultDurations = { intro: 9, loop: 8 };
const beats = {
  trace: { label: "线稿描绘", at: 1.6 },
  color: { label: "星光上色", at: 3.6 },
  rings: { label: "星环点亮", at: 6.1 },
  loop: { label: "循环背景", at: 0 },
};
const defaults = { intro: true, loop: true, fade: 1.2, opacity: 25, autoStart: false };
const isDesktop = window.orbitalDesktop === true;
const desktopFrames = window.webkit?.messageHandlers?.orbitalOverlayFrame;
const desktopLauncher = window.webkit?.messageHandlers?.orbitalDesktopStart;
let desktopPlaying = false;
let lastDesktopOpacity;
if (isDesktop) document.documentElement.classList.add("desktop-overlay");
if (desktopLauncher) $("desktop-controls").hidden = false;

function savedSettings() {
  try {
    return window.orbitalSettings || JSON.parse(localStorage.getItem("orbital.settings")) || {};
  } catch {
    return {};
  }
}

const settings = { ...defaults, ...savedSettings() };
const durations = { ...defaultDurations };
const sources = { intro: null, loop: null };
let mode = "intro";
let playing = false;
let sequence = false;
let position = 0;
let lastFrame = null;
let frameID = 0;
let mediaURL = null;
let highlightedBeat;

function fill(input) {
  const percent = (input.value - input.min) / (input.max - input.min) * 100;
  input.style.setProperty("--fill", percent + "%");
}

function stamp(seconds) {
  const minute = Math.floor(seconds / 60).toString().padStart(2, "0");
  const second = Math.floor(seconds % 60).toString().padStart(2, "0");
  return minute + ":" + second;
}

function smoothBetween(start, end, now) {
  const t = Math.max(0, Math.min(1, (now - start) / (end - start)));
  return t * t * (3 - 2 * t);
}

function showMedia() {
  const source = sources[mode];
  if (source?.url !== mediaURL) {
    mediaURL = source?.url;
    video.pause();
    video.hidden = !source?.video;
    artwork.hidden = !!source?.video;
    if (source?.video) {
      video.src = source.url;
      video.loop = mode === "loop";
    } else {
      video.removeAttribute("src");
      video.load();
    }
  }
  $("restore").hidden = !source;
  $("storyboard").hidden = Boolean(sources.intro);
  const defaultImage = mode === "intro" ? "observer.jpg" : "eclipse.jpg";
  const image = source && !source.video ? source.url : defaultImage;
  artwork.classList.add("has-image");
  artwork.style.backgroundImage = 'url("' + image + '")';
  thumbnail.style.backgroundImage = 'url("' + image + '")';
  $("asset-name").textContent = source?.name || (mode === "intro" ? "星轨观测员" : "暗面轨道");
  $("asset-type").textContent = source ? (mode === "intro" ? "本次导入 · 开场" : "本次导入 · 循环背景") : (mode === "intro" ? "默认画面 · 开场" : "默认画面 · 循环背景");
  $("scene-title").textContent = source ? source.name.replace(/\.[^.]+$/, "") : (mode === "intro" ? "星轨观测员" : "暗面轨道");
}

function renderStory(fade) {
  const showingStory = mode === "intro" && !sources.intro;
  stage.dataset.story = showingStory;
  if (showingStory) {
    const ink = smoothBetween(0, 2.15, position);
    const paint = smoothBetween(2.15, 4.6, position);
    const rings = smoothBetween(4.55, 5.85, position);
    const glow = 0.78 + 0.22 * Math.sin(position * 5);
    stage.style.setProperty("--ink-stop", (48 + ink * 55) + "%");
    stage.style.setProperty("--paint-stop", (paint * 104) + "%");
    stage.style.setProperty("--paint-alpha", smoothBetween(2.15, 2.8, position));
    stage.style.setProperty("--guide-offset", 1 - smoothBetween(0, 1.7, position));
    stage.style.setProperty("--guide-alpha", (0.35 + ink * 0.38) * (1 - paint));
    stage.style.setProperty("--ring-alpha", rings * glow * (1 - fade));
    stage.style.setProperty("--ring-scale", 0.78 + 0.23 * rings + 0.035 * glow);
    stage.style.setProperty("--star-alpha", rings * (1 - fade) * (0.54 + 0.34 * glow));
    stage.style.setProperty("--star-drift", (rings * 13) + "px");
  }

  let beat = mode === "loop" ? "loop" : "";
  if (showingStory) beat = position >= 4.55 ? "rings" : position >= 2.15 ? "color" : "trace";
  if (beat !== highlightedBeat) {
    highlightedBeat = beat;
    $("phase-name").textContent = showingStory ? beats[beat].label : "";
    shotButtons.forEach((button) => button.setAttribute("aria-pressed", button.dataset.beat === beat));
  }
}

function render() {
  const duration = durations[mode];
  const progress = Math.min(1, position / duration);
  const loopOpacity = settings.opacity / 100;
  const fade = Math.min(duration, settings.fade);
  const eased = smoothBetween(duration - fade, duration, position);
  const opacity = mode === "loop"
    ? loopOpacity
    : 1 - eased * (1 - (settings.loop ? loopOpacity : 0));
  stage.style.setProperty("--art-opacity", opacity);
  if (desktopPlaying) {
    const sentOpacity = Math.round(opacity * 100) / 100;
    if (sentOpacity !== lastDesktopOpacity) {
      lastDesktopOpacity = sentOpacity;
      desktopFrames.postMessage({ opacity: sentOpacity });
    }
  }
  const blend = mode === "intro" && settings.loop && !sources.intro && !sources.loop ? eased : 0;
  stage.style.setProperty("--blend", blend);
  const zoom = mode === "loop" ? (1 - Math.cos(progress * Math.PI * 2)) / 2 : progress;
  stage.style.setProperty("--progress", zoom);
  stage.dataset.mode = mode;
  stage.dataset.revealed = eased >= 0.57 && mode === "intro";
  renderStory(eased);
  $("skip").hidden = mode !== "intro" || !playing;
  $("toggle-play").querySelector("use").setAttribute("href", playing ? "#pause" : "#play");
  $("toggle-play").setAttribute("aria-label", playing ? "暂停" : "播放");
  $("current-time").textContent = stamp(position + 0.0001);
  $("total-time").textContent = stamp(duration);
  $("seek").max = duration;
  $("seek").value = position;
  fill($("seek"));
}

function syncVideo() {
  if (video.hidden) return;
  if (video.readyState > 0 && Math.abs(video.currentTime - position) > 0.15) {
    video.currentTime = Math.min(position, video.duration);
  }
  if (playing) video.play().catch(() => {});
  else video.pause();
}

function rewind(nextMode) {
  mode = nextMode;
  position = 0;
  lastFrame = null;
  $("asset-status").hidden = true;
  modeButtons.forEach((button) => {
    const selected = button.dataset.mode === mode;
    button.classList.toggle("selected", selected);
    button.setAttribute("aria-pressed", selected);
  });
  showMedia();
  syncVideo();
  render();
}

function setPlaying(value) {
  playing = value;
  lastFrame = null;
  cancelAnimationFrame(frameID);
  if (playing) frameID = requestAnimationFrame(advance);
  syncVideo();
  render();
}

function advance(now) {
  if (!playing) return;
  if (lastFrame !== null) position += Math.min(0.1, (now - lastFrame) / 1000);
  lastFrame = now;
  if (position >= durations[mode]) {
    if (mode === "loop") {
      position %= durations.loop;
      syncVideo();
    } else if (sequence && settings.loop) {
      rewind("loop");
    } else {
      position = durations.intro;
      setPlaying(false);
      if (desktopPlaying) desktopFrames.postMessage({ finished: true });
      return;
    }
  }
  render();
  frameID = requestAnimationFrame(advance);
}

function updateControls() {
  $("intro-enabled").checked = settings.intro;
  $("loop-enabled").checked = settings.loop;
  $("auto-start").checked = settings.autoStart;
  $("fade").value = settings.fade;
  $("opacity").value = settings.opacity;
  $("fade").disabled = !settings.intro;
  $("opacity").disabled = !settings.loop;
  $("fade-value").textContent = settings.fade.toFixed(1) + " 秒";
  $("opacity-value").textContent = settings.opacity + "%";
  fill($("fade"));
  fill($("opacity"));
  render();
}

function selectMode(nextMode) {
  sequence = false;
  setPlaying(false);
  rewind(nextMode);
}

modeButtons.forEach((button) => button.addEventListener("click", () => selectMode(button.dataset.mode)));
shotButtons.forEach((button) => button.addEventListener("click", () => {
  const beat = button.dataset.beat;
  selectMode(beat === "loop" ? "loop" : "intro");
  position = beats[beat].at;
  render();
}));
function playSequence() {
  if (!settings.intro && !settings.loop) {
    setPlaying(false);
    $("save-status").textContent = "先开启开场或循环背景";
    return;
  }
  sequence = true;
  rewind(settings.intro ? "intro" : "loop");
  setPlaying(true);
}

$("preview").addEventListener("click", playSequence);
$("desktop-start").addEventListener("click", () => {
  if (!settings.intro && !settings.loop) {
    $("desktop-status").textContent = "先开启开场或循环背景";
    return;
  }
  desktopLauncher?.postMessage(settings);
});
window.orbitalPlayDesktop = () => {
  if (!isDesktop || !desktopFrames) return;
  desktopPlaying = true;
  playSequence();
};
$("toggle-play").addEventListener("click", () => {
  if (!playing && position >= durations[mode]) rewind(mode);
  setPlaying(!playing);
});
$("restart").addEventListener("click", () => rewind(mode));
$("skip").addEventListener("click", () => {
  if (settings.loop) {
    rewind("loop");
    setPlaying(true);
  } else {
    position = durations.intro;
    setPlaying(false);
  }
});
$("seek").addEventListener("input", (event) => {
  position = Number(event.target.value);
  lastFrame = null;
  syncVideo();
  render();
});

const controls = [
  ["intro-enabled", "intro"], ["loop-enabled", "loop"],
  ["fade", "fade"], ["opacity", "opacity"], ["auto-start", "autoStart"],
];
for (const [id, key] of controls) {
  $(id).addEventListener("input", (event) => {
    const target = event.target;
    settings[key] = target.type === "checkbox" ? target.checked : Number(target.value);
    $("save-status").textContent = "有未保存的设置";
    updateControls();
  });
}
$("save").addEventListener("click", () => {
  try {
    const nativeSave = window.webkit?.messageHandlers?.orbitalSave;
    if (nativeSave) nativeSave.postMessage(settings);
    else localStorage.setItem("orbital.settings", JSON.stringify(settings));
    $("save-status").textContent = "已保存到这台 Mac";
  } catch {
    $("save-status").textContent = "保存失败，请再试一次";
  }
});

$("restore").addEventListener("click", () => {
  const source = sources[mode];
  if (!source) return;
  URL.revokeObjectURL(source.url);
  sources[mode] = null;
  durations[mode] = defaultDurations[mode];
  selectMode(mode);
});

$("import").addEventListener("click", () => $("file").click());
$("file").addEventListener("change", (event) => {
  const file = event.target.files[0];
  event.target.value = "";
  if (!file) return;
  const targetMode = mode;
  const isVideo = file.type.startsWith("video/") || /\.(mp4|mov|webm)$/i.test(file.name);
  const candidate = URL.createObjectURL(file);
  const probe = isVideo ? document.createElement("video") : new Image();
  const accept = () => {
    if (sources[targetMode]) URL.revokeObjectURL(sources[targetMode].url);
    sources[targetMode] = { url: candidate, name: file.name, video: isVideo };
    durations[targetMode] = isVideo ? probe.duration : defaultDurations[targetMode];
    if (mode === targetMode) {
      selectMode(targetMode);
      $("asset-status").textContent = "素材已载入，本次会话可预览。";
      $("asset-status").hidden = false;
    }
  };
  probe.onerror = () => {
    URL.revokeObjectURL(candidate);
    $("asset-status").textContent = "无法预览此文件，请试试 PNG、JPEG 或 H.264 MP4。";
    $("asset-status").hidden = false;
  };
  if (isVideo) {
    probe.preload = "metadata";
    probe.onloadedmetadata = () => {
      if (Number.isFinite(probe.duration) && probe.duration > 0) accept();
      else probe.onerror();
    };
  } else probe.onload = accept;
  probe.src = candidate;
});
video.addEventListener("loadedmetadata", syncVideo);
updateControls();
showMedia();
