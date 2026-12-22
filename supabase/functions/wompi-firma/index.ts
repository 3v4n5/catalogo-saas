// Prepara un cobro de Wompi: el precio lo pone el servidor y se firma con la llave de integridad.
// Secretos: WOMPI_PUBLICA, WOMPI_INTEGRIDAD.  Desplegar SIN "Verify JWT".
const PRECIOS: Record<string, { m: number; a: number }> = {
  esencial: { m: 4900000, a: 49000000 },
  negocio: { m: 8900000, a: 89000000 },
  pro: { m: 14900000, a: 149000000 },
};
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...CORS, "Content-Type": "application/json" } });
// Llama a la base con la llave de servicio: prueba la nueva (sb_secret_…) y luego la heredada (JWT).
function clavesServicio(): string[] {
  const out: string[] = [];
  try { const m = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}"); for (const v of Object.values(m)) if (typeof v === "string") out.push(v); } catch { /* sin llaves nuevas */ }
  const s = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"); if (s) out.push(s);
  return out;
}
const cab = (k: string) => (k.startsWith("eyJ") ? { apikey: k, Authorization: `Bearer ${k}` } : { apikey: k });
async function base(ruta: string, init: RequestInit = {}) {
  const url = Deno.env.get("SUPABASE_URL")!;
  let ultima: Response | null = null;
  for (const k of clavesServicio()) {
    ultima = await fetch(url + ruta, { ...init, headers: { ...(init.headers || {}), ...cab(k) } });
    if (ultima.status !== 401 && ultima.status !== 403) return ultima;
  }
  return ultima ?? new Response("sin llave", { status: 500 });
}
async function sha256(t: string) {
  const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(t));
  return [...new Uint8Array(h)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "Método no permitido" }, 405);
  try {
    const { producto, slug, nivel, periodo } = await req.json();
    if (!["catalogo", "agenda", "menu", "talleres"].includes(producto) || !PRECIOS[nivel] || !["m", "a"].includes(periodo) || !/^[a-z0-9-]{1,80}$/.test(String(slug))) {
      return json({ error: "Datos de pago inválidos." }, 400);
    }
    const pub = Deno.env.get("WOMPI_PUBLICA")?.trim(), integ = Deno.env.get("WOMPI_INTEGRIDAD")?.trim();
    if (!pub || !integ) return json({ error: "Los pagos aún no están configurados." }, 503);
    const modo = pub.startsWith("pub_test_") ? "test" : "prod";
    if (!integ.startsWith(`${modo}_integrity_`)) {
      return json({ error: `La llave de integridad guardada no es la de ${modo === "test" ? "pruebas" : "producción"}.`, revisar: "WOMPI_INTEGRIDAD", empieza: integ.slice(0, 5) }, 503);
    }

    const tabla = ({ catalogo: "negocios", agenda: "ag_negocios", menu: "mn_negocios", talleres: "tl_negocios" } as Record<string, string>)[producto];
    const r = await base(`/rest/v1/${tabla}?select=slug&slug=eq.${encodeURIComponent(slug)}`);
    if (!r.ok) { console.error("consulta negocio", r.status, await r.text()); return json({ error: "No se pudo verificar el negocio.", codigo: r.status }, 502); }
    const filas = await r.json();
    if (!filas.length) return json({ error: "No encontramos ese negocio." }, 404);

    const monto = PRECIOS[nivel][periodo as "m" | "a"];
    const reference = [producto, slug, nivel, periodo, crypto.randomUUID().replace(/-/g, "").slice(0, 10)].join("__");
    const signature = await sha256(`${reference}${monto}COP${integ}`);
    return json({ publicKey: pub, currency: "COP", amountInCents: monto, reference, signature });
  } catch {
    return json({ error: "No se pudo preparar el pago." }, 500);
  }
});
