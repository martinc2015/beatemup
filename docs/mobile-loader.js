// The desktop pack remains the same. Reuse its assets and load only the small mobile update.
export function usesTouchLayout(nav = navigator) {
  return /android|iphone|ipod|ipad/i.test(nav.userAgent) ||
    (nav.platform === "MacIntel" && nav.maxTouchPoints > 1);
}

const read = async (href) => {
  const result = await fetch(href, { credentials: "same-origin" });
  if (!result.ok) throw new Error("No se pudo cargar la versión para celular. Recargá la página.");
  return new Uint8Array(await result.arrayBuffer());
};

const equal = (a, b) => a.length === b.length && a.every((value, index) => value === b[index]);
const sha256 = async (data) => new Uint8Array(await crypto.subtle.digest("SHA-256", data));

export async function installMobilePack(base, diff) {
  if (diff.length < 76 || String.fromCharCode(...diff.subarray(0, 4)) !== "SDE1") {
    throw new Error("La actualización para celular no es válida.");
  }
  const header = new DataView(diff.buffer, diff.byteOffset, diff.byteLength);
  const bytes = header.getUint32(8, true);
  if (header.getUint32(4, true) !== base.length || bytes === 0 || bytes > 100_000_000 ||
      !equal(await sha256(base), diff.subarray(12, 44))) {
    throw new Error("La actualización para celular no coincide con el juego. Recargá la página.");
  }
  const result = new Uint8Array(bytes);
  let i = 76, pos = 0;
  while (i < diff.length) {
    const kind = diff[i++];
    const first = header.getUint32(i, true);
    i += 4;
    if (kind === 0) {
      const n = header.getUint32(i, true);
      i += 4;
      if (!n || first + n > base.length || pos + n > result.length) throw new Error("Actualización incompleta.");
      result.set(base.subarray(first, first + n), pos);
      pos += n;
    } else if (kind === 1) {
      if (!first || i + first > diff.length || pos + first > result.length) throw new Error("Actualización incompleta.");
      result.set(diff.subarray(i, i + first), pos);
      i += first;
      pos += first;
    } else {
      throw new Error("Actualización no válida.");
    }
  }
  if (pos !== result.length || !equal(await sha256(result), diff.subarray(44, 76))) {
    throw new Error("No se pudo verificar la versión para celular.");
  }
  return result.buffer;
}

export async function startMobile(engine, config, progress, update = "mobile-v1.delta") {
  // Start WebAssembly and the assets concurrently; the archive itself is still the default desktop one.
  const loading = Promise.all([read(config.mainPack), read(update)])
    .then(([base, diff]) => installMobilePack(base, diff))
    .then(pack => engine.preloadFile(pack, "mobile.pck"));
  await Promise.all([loading, engine.init(config.executable)]);
  return engine.start({ args: ["--main-pack", "mobile.pck", ...config.args], onProgress: progress });
}
