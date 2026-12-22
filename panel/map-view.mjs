// Draws the map as SVG, and turns fingers into zooming, moving and taps.

import { cardFor, dotRadius, dots, hit, moved, shapes, span, targetAt, toWorld, viewBox, WHOLE, zoomed } from "./map.mjs";
import { aimed, targets } from "./powers.mjs";
import { FAMILY_COLORS, write } from "./view.mjs";

/** Fingers wobble: less than this many pixels is a tap. */
const TAP_PX = 10;
const BUTTON_ZOOM = 1.6;

/** From this zoom on there's room for the places' names. */
const LABEL_ZOOM = 1.9;

/** A dot is drawn this big and scaled, because browsers don't like tiny text. */
const DRAWN_DOT = 10;

const find = (id) => document.getElementById(id);
const svg = find("map");
const drawn = new Map(); // villager id -> their dot
const fingers = new Map(); // pointer id -> where it is

let world = null;
let view = WHOLE;
let chosen = null;
let drawnGround = "";
let wandered = 0; // pixels since the first finger went down
let hadTwo = false;
let tellAim = () => {};

/** `tell` hears of the spot or the target that was tapped for a power. */
export function onAim(tell) {
  tellAim = tell;
}

/** Call when the map shows and the world has changed. */
export function showMap(newWorld) {
  world = newWorld;
  draw(true);
}

function draw(isNews) {
  if (world === null || world.radius === null) return;
  svg.classList.toggle("is-gliding", isNews); // villagers walk, but don't trail behind a zoom
  svg.setAttribute("viewBox", viewBox(view, world.radius));
  drawGround();
  drawDots();
  drawPin();
  drawCard();
  find("zoom-out").disabled = view.zoom <= 1;
}

function drawGround() {
  const scale = span(view, world.radius);
  const list = shapes(world);
  const all = JSON.stringify([world.radius, scale, chosen, world.aim?.target, list]);
  if (all === drawnGround) return; // most snapshots only move villagers
  drawnGround = all;
  const parts = [part("circle", { class: "island", cx: 0, cy: 0, r: world.radius })];
  for (const shape of list) {
    const isChosen = chosen?.type === shape.type && chosen.id === shape.id;
    parts.push(outline(shape, `${shape.look}${isChosen || shape.id === world.aim?.target ? " is-chosen" : ""}`));
    if (shape.type === "site") parts.push(progressOf(shape));
    if (view.zoom >= LABEL_ZOOM) parts.push(labelOf(shape, scale));
  }
  find("ground").replaceChildren(...parts);
}

function outline(shape, look) {
  if (shape.w === undefined) return part("circle", { class: look, cx: shape.x, cy: shape.z, r: shape.radius });
  const corner = { x: shape.x - shape.w / 2, y: shape.z - shape.d / 2 };
  return part("rect", { class: look, ...corner, width: shape.w, height: shape.d, rx: 0.5 });
}

/** Fills up from the left as the work goes on. */
function progressOf(site) {
  const corner = { x: site.x - site.w / 2, y: site.z - site.d / 2 };
  return part("rect", { class: "built", ...corner, width: site.w * site.progress, height: site.d, rx: 0.5 });
}

function labelOf(shape, scale) {
  const bottom = shape.z + (shape.d === undefined ? shape.radius : shape.d / 2);
  const label = part("text", { class: "place-name", "font-size": scale * 0.035, x: shape.x, y: bottom + scale * 0.04 });
  label.textContent = shape.label;
  return label;
}

function drawDots() {
  const list = dots(world, view);
  const present = new Set(list.map((dot) => dot.id));
  for (const [id, dot] of drawn) {
    if (present.has(id)) continue;
    dot.remove();
    drawn.delete(id);
  }
  const scale = dotRadius(view, world.radius) / DRAWN_DOT;
  for (const about of list) {
    if (!drawn.has(about.id)) {
      const dot = part("g", { class: "dot" });
      dot.append(part("circle", { r: DRAWN_DOT }), part("text", { "font-size": 13, y: 4.5 }));
      drawn.set(about.id, dot);
      find("dots").append(dot);
    }
    const dot = drawn.get(about.id);
    dot.classList.toggle("is-chosen", (chosen?.type === "villager" && chosen.id === about.id) || world.aim?.target === about.id);
    dot.style.setProperty("--family", `var(--family-${about.family % FAMILY_COLORS})`);
    dot.style.transform = `translate(${about.x}px, ${about.z}px) scale(${scale})`;
    write(dot.lastElementChild, about.initial);
  }
}

/** Where the power goes. */
function drawPin() {
  const at = world.aim?.at ?? null;
  const size = span(view, world.radius) * 0.02;
  const parts = at === null ? [] : [part("circle", { class: "aimed", cx: at.x, cy: at.z, r: size }), part("circle", { class: "aimed-dot", cx: at.x, cy: at.z, r: size / 4 })];
  find("pin").replaceChildren(...parts);
}

/** Returns whether the tap was for a power. */
function aimAt(at) {
  const needs = aimed(world)?.needs;
  if (!["aim", "sure"].includes(world.aim?.step) || needs === "nothing") return false;
  if (needs === "spot") {
    tellAim({ at: { x: Math.round(at.x * 10) / 10, z: Math.round(at.z * 10) / 10 } });
    return true;
  }
  const target = targetAt(world, view, at, needs);
  if (target !== null && targets(world).some(({ list }) => list.some((one) => one.id === target))) tellAim({ target });
  return true;
}

function drawCard() {
  const card = cardFor(world, chosen);
  if (card === null) chosen = null;
  find("map-hint").hidden = card !== null;
  find("map-card").hidden = card === null;
  write(find("map-title"), card?.title ?? "");
  write(find("map-lines"), card?.lines.join("\n") ?? "");
}

/** An SVG element. */
function part(tag, attributes) {
  const element = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
  return element;
}

function look(newView) {
  view = newView;
  draw(false);
}

/** The spot in the world under a point on the page. */
function under(point) {
  return toWorld(point, svg.getBoundingClientRect(), view, world.radius);
}

function middle(points) {
  const sum = points.reduce((a, b) => ({ x: a.x + b.x, y: a.y + b.y }));
  return { x: sum.x / points.length, y: sum.y / points.length };
}

function apart([a, b]) {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

const isReady = () => world !== null && world.radius !== null;

svg.addEventListener("pointerdown", (event) => {
  if (!isReady() || fingers.size === 2) return;
  if (fingers.size === 0) [wandered, hadTwo] = [0, false];
  fingers.set(event.pointerId, { x: event.clientX, y: event.clientY });
  hadTwo ||= fingers.size === 2;
  svg.setPointerCapture?.(event.pointerId);
});

svg.addEventListener("pointermove", (event) => {
  const last = fingers.get(event.pointerId);
  if (last === undefined) return;
  const before = [...fingers.values()];
  const now = { x: event.clientX, y: event.clientY };
  fingers.set(event.pointerId, now);
  wandered += Math.hypot(now.x - last.x, now.y - last.y);
  if (!hadTwo && wandered < TAP_PX) return;
  const after = [...fingers.values()];
  const [from, to] = [under(middle(before)), under(middle(after))];
  let next = moved(view, from.x - to.x, from.z - to.z, world.radius);
  if (after.length === 2 && apart(before) > 0) next = zoomed(next, apart(after) / apart(before), from, world.radius);
  look(next);
});

svg.addEventListener("pointerup", (event) => {
  if (!fingers.delete(event.pointerId) || hadTwo || wandered >= TAP_PX) return;
  const at = under({ x: event.clientX, y: event.clientY });
  if (aimAt(at)) return;
  chosen = hit(world, view, at);
  draw(false);
});
svg.addEventListener("pointercancel", (event) => fingers.delete(event.pointerId));

function zoomBy(factor) {
  if (isReady()) look(zoomed(view, factor, view, world.radius));
}

find("zoom-in").addEventListener("click", () => zoomBy(BUTTON_ZOOM));
find("zoom-out").addEventListener("click", () => zoomBy(1 / BUTTON_ZOOM));
