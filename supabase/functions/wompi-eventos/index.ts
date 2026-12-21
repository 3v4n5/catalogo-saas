// Recibe los eventos de Wompi (URL de eventos) y activa el plan.
// El estado y el monto NO se toman del aviso: se consultan a la API de Wompi con el id de la transacción,
// así un aviso falso no puede activar nada. La firma del aviso (WOMPI_EVENTOS) se verifica y se registra.
// Secretos: WOMPI_PUBLICA (para saber si es pruebas o producción), WOMPI_EVENTOS.  Desplegar SIN "Verify JWT".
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
const valor = (o: any, ruta: string) => ruta.split(".").reduce((a, k) => (a == null ? a : a[k]), o);

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok");
  let ev: any;
  try { ev = await req.json(); } catch { return new Response("json", { status: 400 }); }
  if (ev?.event !== "transaction.updated") return new Response("ok");

  // 1) Firma del aviso (informativa: la decisión se toma con los datos de la API de Wompi)
  const secreto = Deno.env.get("WOMPI_EVENTOS")?.trim() || "";
  const props: string[] = ev?.signature?.properties || [];
  const cadena = props.map((p) => String(valor(ev.data, p))).join("") + ev?.timestamp + secreto;
  const firmaOk = !!secreto && (await sha256(cadena)) === String(ev?.signature?.checksum || "").toLowerCase();
  if (!firmaOk) console.warn("firma del aviso no coincide; entorno del aviso:", ev?.environment, "| WOMPI_EVENTOS empieza por:", secreto.slice(0, 5) || "(vacío)");

  // 2) Datos reales de la transacción, directo de Wompi
  const id = String(ev?.data?.transaction?.id || "");
  if (!/^[A-Za-z0-9-]{5,80}$/.test(id)) return new Response("sin id", { status: 400 });
  const pruebas = (Deno.env.get("WOMPI_PUBLICA") || "").trim().startsWith("pub_test_");
  const api = pruebas ? "https://sandbox.wompi.co/v1" : "https://production.wompi.co/v1";
  const w = await fetch(`${api}/transactions/${id}`);
  if (!w.ok) { console.error("no se pudo consultar la transacción", id, w.status); return new Response("reintentar", { status: 502 }); }
  const tx = (await w.json())?.data;
  if (!tx?.id) return new Response("sin transacción", { status: 404 });

  // 3) Registrar y, si corresponde, activar el plan
  const r = await base(`/rest/v1/rpc/saas_pago_wompi`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ p_tx: { id: tx.id, reference: tx.reference, status: tx.status, amount_in_cents: tx.amount_in_cents, currency: tx.currency } }),
  });
  const res = await r.text();
  console.log("wompi", tx.reference, tx.status, r.status, res, firmaOk ? "firma ok" : "firma NO coincide");
  return new Response("ok");
});
