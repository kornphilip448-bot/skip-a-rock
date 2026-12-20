// Shared 3D building blocks for the Skip a Rock thumbnail and icon (Three.js).
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';

export { THREE };

export function setup(width, height, { fov = 45, bloom = 0.55 } = {}) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
  renderer.setSize(width, height);
  renderer.setPixelRatio(1);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  document.getElementById('stage').appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(fov, width / height, 0.1, 2000);

  const hemi = new THREE.HemisphereLight(0xcfefff, 0x4a7a5a, 1.4);
  scene.add(hemi);
  const sun = new THREE.DirectionalLight(0xfff4dd, 2.6);
  sun.position.set(30, 50, 25);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.camera.left = -20; sun.shadow.camera.right = 20;
  sun.shadow.camera.top = 20; sun.shadow.camera.bottom = -20;
  sun.shadow.bias = -0.0005;
  scene.add(sun);
  const rim = new THREE.DirectionalLight(0xbfe0ff, 1.2);
  rim.position.set(-20, 15, -30);
  scene.add(rim);

  const composer = new EffectComposer(renderer);
  composer.addPass(new RenderPass(scene, camera));
  composer.addPass(new UnrealBloomPass(new THREE.Vector2(width, height), bloom, 0.5, 0.82));
  composer.addPass(new OutputPass());
  return { renderer, scene, camera, composer };
}

export function skyTexture(top = '#2fa8ff', bottom = '#c9f0ff') {
  const c = document.createElement('canvas'); c.width = 4; c.height = 512;
  const g = c.getContext('2d');
  const grad = g.createLinearGradient(0, 0, 0, 512);
  grad.addColorStop(0, top); grad.addColorStop(1, bottom);
  g.fillStyle = grad; g.fillRect(0, 0, 4, 512);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

const mat = (color, opts = {}) => new THREE.MeshStandardMaterial({ color, roughness: 0.55, metalness: 0, ...opts });

function box(w, h, d, material, r = 0.12) {
  const m = new THREE.Mesh(new RoundedBoxGeometry(w, h, d, 3, r), material);
  m.castShadow = true; m.receiveShadow = true;
  return m;
}

// Face texture: big excited eyes and an open smile, drawn on a canvas.
function faceTexture(mood = 'excited') {
  const c = document.createElement('canvas'); c.width = 256; c.height = 256;
  const g = c.getContext('2d');
  g.fillStyle = '#f5c542'; g.fillRect(0, 0, 256, 256);
  g.fillStyle = '#1a1a2e';
  // eyes
  for (const x of [84, 172]) {
    g.beginPath(); g.ellipse(x, 104, 22, 30, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#ffffff';
    g.beginPath(); g.ellipse(x + 7, 92, 8, 10, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#1a1a2e';
  }
  // eyebrows raised
  g.lineWidth = 12; g.lineCap = 'round'; g.strokeStyle = '#1a1a2e';
  g.beginPath(); g.moveTo(56, 58); g.quadraticCurveTo(84, 40, 110, 56); g.stroke();
  g.beginPath(); g.moveTo(146, 56); g.quadraticCurveTo(172, 40, 200, 58); g.stroke();
  // open mouth
  g.beginPath(); g.moveTo(80, 160); g.quadraticCurveTo(128, 236, 176, 160); g.closePath();
  g.fillStyle = '#7a1f2b'; g.fill();
  g.beginPath(); g.ellipse(128, 196, 26, 14, 0, 0, Math.PI * 2); g.fillStyle = '#ff6b7a'; g.fill();
  g.beginPath(); g.moveTo(84, 162); g.lineTo(172, 162); g.lineTo(166, 174); g.lineTo(90, 174); g.closePath();
  g.fillStyle = '#ffffff'; g.fill();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

// A blocky avatar. pose: { throwArm: [x,y,z] radians, backArm: [...], legL, legR, head: [...] }
export function avatar(pose = {}) {
  const root = new THREE.Group();
  const skin = mat(0xf5c542);
  const shirt = mat(0x2f7de1);
  const jacket = mat(0x23283a);
  const pants = mat(0x2d3a8c);
  const shoe = mat(0xf2f2f2);
  const hair = mat(0x8a4b1f, { roughness: 0.8 });

  const hips = new THREE.Group(); hips.position.y = 2.0; root.add(hips);
  const legGeo = (side) => {
    const g = new THREE.Group(); g.position.set(side * 0.5, 0, 0);
    const leg = box(0.95, 2.0, 0.95, pants); leg.position.y = -1.0; g.add(leg);
    const sh = box(1.0, 0.35, 1.1, shoe, 0.1); sh.position.set(0, -1.9, 0.05); g.add(sh);
    return g;
  };
  const legL = legGeo(-1), legR = legGeo(1);
  legL.rotation.set(...(pose.legL || [0, 0, 0])); legR.rotation.set(...(pose.legR || [0, 0, 0]));
  hips.add(legL, legR);

  const torso = new THREE.Group(); torso.position.y = 2.0; root.add(torso);
  torso.rotation.set(...(pose.torso || [0, 0, 0]));
  const body = box(2.0, 2.0, 1.0, jacket); body.position.y = 1.0; torso.add(body);
  const front = box(0.9, 1.9, 0.1, shirt, 0.03); front.position.set(0, 1.0, 0.51); torso.add(front);

  const armGeo = (side, rot) => {
    const g = new THREE.Group(); g.position.set(side * 1.5, 1.8, 0);
    const sleeve = box(0.95, 1.3, 0.95, jacket); sleeve.position.y = -0.55; g.add(sleeve);
    const hand = box(0.9, 0.8, 0.9, skin); hand.position.y = -1.55; g.add(hand);
    g.rotation.set(...rot);
    return g;
  };
  const throwArm = armGeo(1, pose.throwArm || [0, 0, 0]);
  const backArm = armGeo(-1, pose.backArm || [0, 0, 0]);
  torso.add(throwArm, backArm);

  const head = new THREE.Group(); head.position.y = 2.0; torso.add(head);
  head.rotation.set(...(pose.head || [0, 0, 0]));
  const skull = box(1.25, 1.25, 1.25, skin, 0.3); skull.position.y = 0.65; head.add(skull);
  const face = new THREE.Mesh(new THREE.PlaneGeometry(1.05, 1.05), new THREE.MeshStandardMaterial({ map: faceTexture(), roughness: 0.6 }));
  face.position.set(0, 0.62, 0.635); head.add(face);
  // chunky hair: a cap plus a swoop and back block
  const cap = box(1.4, 0.45, 1.4, hair, 0.18); cap.position.y = 1.35; head.add(cap);
  const swoop = box(1.0, 0.5, 0.5, hair, 0.18); swoop.position.set(0.25, 1.2, 0.55); swoop.rotation.z = -0.35; head.add(swoop);
  const back = box(1.4, 0.9, 0.4, hair, 0.15); back.position.set(0, 0.9, -0.55); head.add(back);

  root.userData = { throwArm, backArm, head, torso };
  return root;
}

// A flat skipping stone, optionally glowing.
export function rock(glow = 0xffd23f, intensity = 1.6) {
  const g = new THREE.Group();
  const geo = new THREE.SphereGeometry(1, 32, 16); geo.scale(1, 0.32, 0.85);
  const stone = new THREE.Mesh(geo, mat(0xa7b1bd, { roughness: 0.4, emissive: glow, emissiveIntensity: intensity * 0.25 }));
  stone.castShadow = true; g.add(stone);
  const aura = new THREE.Mesh(new THREE.SphereGeometry(1.35, 24, 12), new THREE.MeshBasicMaterial({ color: glow, transparent: true, opacity: 0.25 }));
  aura.scale.set(1, 0.5, 0.9); g.add(aura);
  return g;
}

export function splashRing(radius, color = 0xffffff, thickness = 0.12, opacity = 1) {
  const m = new THREE.Mesh(new THREE.TorusGeometry(radius, thickness * radius, 8, 64),
    new THREE.MeshBasicMaterial({ color, transparent: opacity < 1, opacity }));
  m.rotation.x = Math.PI / 2;
  return m;
}

// Water with zone bands that get deeper toward the horizon.
export function ocean(bands) {
  const c = document.createElement('canvas'); c.width = 16; c.height = 1024;
  const g = c.getContext('2d');
  // bands: [{ to: 0..1 (distance fraction), color }], from near (0) to far (1)
  // smooth gradient from near (canvas bottom) to far (canvas top)
  const grad = g.createLinearGradient(0, 1024, 0, 0);
  grad.addColorStop(0, bands[0].color);
  for (const b of bands) grad.addColorStop(Math.min(1, b.to), b.color);
  g.fillStyle = grad; g.fillRect(0, 0, 16, 1024);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  const plane = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshStandardMaterial({ map: t, roughness: 0.18, metalness: 0.05 }));
  plane.rotation.x = -Math.PI / 2;
  plane.receiveShadow = true;
  return plane;
}

// A galaxy texture for the Mythic creature.
export function galaxyTexture() {
  const c = document.createElement('canvas'); c.width = 512; c.height = 256;
  const g = c.getContext('2d');
  const grad = g.createLinearGradient(0, 0, 512, 256);
  grad.addColorStop(0, '#2a0b6e'); grad.addColorStop(0.5, '#7b2cd6'); grad.addColorStop(1, '#ff4fb8');
  g.fillStyle = grad; g.fillRect(0, 0, 512, 256);
  let seed = 7; const rnd = () => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  for (let i = 0; i < 260; i++) {
    g.fillStyle = `rgba(255,255,255,${0.4 + rnd() * 0.6})`;
    const r = rnd() * 2.2 + 0.4; g.beginPath(); g.arc(rnd() * 512, rnd() * 256, r, 0, Math.PI * 2); g.fill();
  }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

// Galaxy Whale leaping out of the water.
export function galaxyWhale() {
  const g = new THREE.Group();
  const skin = new THREE.MeshStandardMaterial({ map: galaxyTexture(), roughness: 0.35, emissive: 0x7b2cd6, emissiveIntensity: 0.35 });
  const belly = new THREE.MeshStandardMaterial({ color: 0xffd6f5, roughness: 0.5, emissive: 0xff7ad9, emissiveIntensity: 0.2 });
  const bodyGeo = new THREE.SphereGeometry(1, 48, 32); bodyGeo.scale(3.2, 1.6, 1.7);
  const body = new THREE.Mesh(bodyGeo, skin); g.add(body);
  const bellyGeo = new THREE.SphereGeometry(1, 32, 16); bellyGeo.scale(2.9, 1.1, 1.45);
  const b = new THREE.Mesh(bellyGeo, belly); b.position.set(0.3, -0.55, 0); g.add(b);
  // tail
  const stalkGeo = new THREE.SphereGeometry(1, 24, 16); stalkGeo.scale(1.8, 0.7, 0.8);
  const stalk = new THREE.Mesh(stalkGeo, skin); stalk.position.set(-3.6, 0.35, 0); stalk.rotation.z = 0.35; g.add(stalk);
  for (const s of [-1, 1]) {
    const flukeGeo = new THREE.SphereGeometry(1, 24, 12); flukeGeo.scale(1.5, 0.22, 0.7);
    const fluke = new THREE.Mesh(flukeGeo, skin); fluke.position.set(-5.0, 1.0, s * 0.95); fluke.rotation.set(s * 0.5, s * 0.4, 0.6); g.add(fluke);
  }
  // fins
  for (const s of [-1, 1]) {
    const finGeo = new THREE.SphereGeometry(1, 16, 12); finGeo.scale(1.1, 0.2, 0.5);
    const fin = new THREE.Mesh(finGeo, skin); fin.position.set(0.6, -0.9, s * 1.6); fin.rotation.set(s * 0.6, 0, -0.5); g.add(fin);
  }
  // eye
  const eye = new THREE.Mesh(new THREE.SphereGeometry(0.33, 16, 16), new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.2 }));
  eye.position.set(2.2, 0.35, 1.35); g.add(eye);
  const pupil = new THREE.Mesh(new THREE.SphereGeometry(0.19, 16, 16), new THREE.MeshStandardMaterial({ color: 0x14102a, roughness: 0.1 }));
  pupil.position.set(2.32, 0.38, 1.6); g.add(pupil);
  // glow aura
  const auraGeo = new THREE.SphereGeometry(1, 32, 16); auraGeo.scale(4.4, 2.4, 2.4);
  const aura = new THREE.Mesh(auraGeo, new THREE.MeshBasicMaterial({ color: 0xff6bd5, transparent: true, opacity: 0.18 }));
  aura.position.x = -0.6; g.add(aura);
  return g;
}

// White water splash: a crown of droplets.
export function splashCrown(radius = 3, count = 14, height = 2.5) {
  const g = new THREE.Group();
  const m = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.3, emissive: 0xbfefff, emissiveIntensity: 0.4 });
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2;
    const h = height * (0.6 + 0.4 * Math.abs(Math.sin(i * 1.7)));
    const geo = new THREE.ConeGeometry(radius * 0.13, h, 8);
    const d = new THREE.Mesh(geo, m);
    d.position.set(Math.cos(a) * radius, h / 2, Math.sin(a) * radius);
    d.rotation.set(Math.sin(a) * 0.35, 0, -Math.cos(a) * 0.35);
    g.add(d);
  }
  const base = splashRing(radius, 0xffffff, 0.16);
  base.position.y = 0.05; g.add(base);
  return g;
}

export function dock(width = 7, length = 10) {
  const g = new THREE.Group();
  const woodA = mat(0xb5793f, { roughness: 0.8 }), woodB = mat(0x9c6533, { roughness: 0.8 });
  const planks = 7;
  for (let i = 0; i < planks; i++) {
    const p = box(width / planks - 0.08, 0.5, length, i % 2 ? woodA : woodB, 0.06);
    p.position.set(-width / 2 + (i + 0.5) * (width / planks), 0, 0);
    g.add(p);
  }
  for (const x of [-width / 2 + 0.3, width / 2 - 0.3]) for (const z of [-length / 2 + 0.4, length / 2 - 0.4]) {
    const post = box(0.6, 4, 0.6, mat(0x6e4422, { roughness: 0.9 }), 0.08);
    post.position.set(x, -1.8, z); g.add(post);
  }
  return g;
}

export async function render(composer) {
  await document.fonts.ready;
  composer.render();
  document.body.dataset.done = '1';
}
