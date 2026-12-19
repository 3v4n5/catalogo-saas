/* Capa de datos del catálogo. Dos motores con la misma interfaz:
   · demo      → localStorage (sin servidor, para probar)
   · supabase  → PostgREST + Auth + Storage por fetch (sin librerías)            */
(() => {
  const C = window.CFG || {};
  const SB = !!(C.supabaseUrl && C.supabaseKey);
  const base = (C.supabaseUrl || '').replace(/\/$/, '');
  const hoy = () => new Date().toISOString();
  const uid = () => (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2));
  const slugify = s => String(s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40) || 'negocio';
  const num = v => (v === '' || v == null || isNaN(Number(v))) ? null : Number(v);
  const LIM = ['marca', 'modelo', 'tipo', 'color', 'transmision', 'combustible', 'motor', 'traccion', 'nota'];

  /* ─────────── imágenes: redimensiona en el navegador ─────────── */
  async function procesar(file, max, q) {
    const bmp = await createImageBitmap(file, { imageOrientation: 'from-image' });
    const k = Math.min(1, max / Math.max(bmp.width, bmp.height));
    const w = Math.round(bmp.width * k), h = Math.round(bmp.height * k);
    const cv = document.createElement('canvas'); cv.width = w; cv.height = h;
    cv.getContext('2d').drawImage(bmp, 0, 0, w, h); bmp.close && bmp.close();
    let blob = await new Promise(r => cv.toBlob(r, 'image/webp', q));
    if (!blob || blob.type !== 'image/webp') blob = await new Promise(r => cv.toBlob(r, 'image/jpeg', q));
    return blob; // sin EXIF: el canvas no conserva metadatos (ni GPS)
  }
  const aDataUrl = b => new Promise(r => { const f = new FileReader(); f.onload = () => r(f.result); f.readAsDataURL(b); });
  const ext = b => b.type === 'image/webp' ? 'webp' : 'jpg';

  /* ─────────── MODO DEMO ─────────── */
  const KD = 'catalogo-demo-v2';
  const semilla = () => ({
    sesion: false,
    negocio: { id: 'n1', slug: C.slug || 'demo', nombre: 'AutoMax Cali', cargo: 'Asesora comercial · Usados certificados', ciudad: 'Cali', telefono: '300 000 0000', whatsapp: '573000000000', correo: '', instagram: '', horario: 'Lun a sáb · 8 am a 6 pm', direccion: '', foto_url: '', destacado: 'ABC123', color_marca: '', fuente: 'moderna', plan: 'prueba', activo_hasta: new Date(Date.now() + 12 * 864e5).toISOString(), ejemplo: true },
    vehiculos: [
      { id: 'v1', ref: 'ABC123', marca: 'Kia', modelo: 'Sportage Zenith', tipo: 'SUV', color: 'Gris', anio: 2023, km: 24000, precio: 118000000, transmision: 'Automática', combustible: 'Gasolina', motor: '2.0', traccion: '4x2', vendido: false, oculto: false, orden: 0, fotos: [] },
      { id: 'v2', ref: 'DEF456', marca: 'Mazda', modelo: 'Mazda 3 Touring', tipo: 'Sedán', color: 'Rojo', anio: 2022, km: 38000, precio: 86500000, transmision: 'Automática', combustible: 'Gasolina', motor: '2.0', traccion: '4x2', vendido: false, oculto: false, orden: 1, fotos: [] },
      { id: 'v3', ref: 'GHI789', marca: 'Renault', modelo: 'Kwid', tipo: 'Hatchback', color: 'Blanco', anio: 2021, km: 52000, precio: 41000000, transmision: 'Mecánica', combustible: 'Gasolina', motor: '1.0', traccion: '4x2', vendido: true, oculto: false, orden: 2, fotos: [] },
    ],
  });
  const leerD = () => { try { return JSON.parse(localStorage.getItem(KD)) || semilla(); } catch { return semilla(); } };
  const guardarD = d => { try { localStorage.setItem(KD, JSON.stringify(d)); } catch (e) { throw new Error('El navegador se quedó sin espacio de prueba. Borra fotos o usa Supabase para guardar de verdad.'); } };

  const demo = {
    modo: 'demo',
    async publico() { const d = leerD(); return { negocio: d.negocio, vehiculos: d.vehiculos.filter(v => !v.oculto) }; },
    async sesion() { return leerD().sesion ? { email: 'demo@catalogo.local' } : null; },
    async entrar() { const d = leerD(); d.sesion = true; guardarD(d); return { email: 'demo@catalogo.local' }; },
    async registrar(e, p, nombre) { return demo.entrar(e, p); },
    async salir() { const d = leerD(); d.sesion = false; guardarD(d); },
    async miNegocio() { return leerD().negocio; },
    async guardarNegocio(n) { const d = leerD(); d.negocio = { ...d.negocio, ...n }; guardarD(d); return d.negocio; },
    async borrarNegocio() { const d = semilla(); d.vehiculos = []; d.negocio = { ...d.negocio, nombre: '', cargo: '', telefono: '', whatsapp: '', foto_url: '', destacado: '', ejemplo: false }; d.sesion = false; guardarD(d); },
    async vehiculos() { return leerD().vehiculos.slice().sort((a, b) => a.orden - b.orden); },
    async guardarVehiculo(v) {
      const d = leerD(); const x = { ...v };
      if (d.vehiculos.some(o => o.ref.toLowerCase() === x.ref.toLowerCase() && o.id !== x.id)) throw new Error('Ya tienes un vehículo con esa placa o referencia.');
      if (!x.id) { x.id = uid(); x.orden = d.vehiculos.length ? Math.max(...d.vehiculos.map(o => o.orden)) + 1 : 0; d.vehiculos.push(x); }
      else d.vehiculos = d.vehiculos.map(o => o.id === x.id ? { ...o, ...x } : o);
      guardarD(d); return x;
    },
    async borrarVehiculo(id) { const d = leerD(); d.vehiculos = d.vehiculos.filter(o => o.id !== id); guardarD(d); },
    async subirFoto(ref, file) {
      const g = await aDataUrl(await procesar(file, 900, .72)), t = await aDataUrl(await procesar(file, 360, .7));
      return { g, t };
    },
    async subirPerfil(file) { return aDataUrl(await procesar(file, 320, .8)); },
    async quitarFotos() {},
    enlace(slug) { return 'index.html' + (slug && slug !== 'demo' ? '?n=' + slug : ''); },
    reiniciar() { localStorage.removeItem(KD); },
  };

  /* ─────────── MODO SUPABASE ─────────── */
  const KS = 'catalogo-sb-sesion';
  let ses = null; try { ses = JSON.parse(localStorage.getItem(KS)); } catch {}
  const guardarSes = s => { ses = s; s ? localStorage.setItem(KS, JSON.stringify(s)) : localStorage.removeItem(KS); };
  const H = (auth, extra) => ({ apikey: C.supabaseKey, Authorization: 'Bearer ' + (auth && ses ? ses.access_token : C.supabaseKey), ...extra });
  async function falla(r) {
    let m = ''; try { const j = await r.json(); m = j.msg || j.message || j.error_description || j.error || ''; } catch {}
    throw new Error(traducir(m) || 'Error ' + r.status);
  }
  const traducir = m => ({
    'Invalid login credentials': 'Correo o contraseña incorrectos.',
    'Email not confirmed': 'Falta confirmar tu correo. Revisa tu bandeja de entrada.',
    'User already registered': 'Ese correo ya tiene cuenta.',
  }[m] || (/duplicate key.*ref/i.test(m) ? 'Ya tienes un vehículo con esa placa o referencia.' : m));
  async function refrescar() {
    if (!ses || !ses.refresh_token) return false;
    const r = await fetch(base + '/auth/v1/token?grant_type=refresh_token', { method: 'POST', headers: { apikey: C.supabaseKey, 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: ses.refresh_token }) });
    if (!r.ok) { guardarSes(null); return false; }
    guardarSes(await r.json()); return true;
  }
  async function api(path, o = {}, auth = true) {
    const hacer = () => fetch(base + path, { ...o, headers: H(auth, o.headers) });
    let r = await hacer();
    if (r.status === 401 && auth && await refrescar()) r = await hacer();
    if (!r.ok) await falla(r);
    return r.status === 204 ? null : r.headers.get('content-type')?.includes('json') ? r.json() : r;
  }
  const J = { 'Content-Type': 'application/json' };
  const pub = p => `${base}/storage/v1/object/public/fotos/${p}`;
  let miN = null;

  const sb = {
    modo: 'supabase',
    async publico(slug) {
      const n = (await api('/rest/v1/negocios?select=*&slug=eq.' + encodeURIComponent(slug) + '&publicado=eq.true&limit=1', {}, false))[0];
      if (!n) return { negocio: null, vehiculos: [] };
      const v = await api('/rest/v1/vehiculos?select=*&oculto=eq.false&order=orden.asc&negocio_id=eq.' + n.id, {}, false);
      return { negocio: n, vehiculos: v };
    },
    async sesion() { if (!ses) return null; if (ses.expires_at && ses.expires_at * 1000 < Date.now() + 30000 && !(await refrescar())) return null; return ses ? { email: ses.user?.email || '' } : null; },
    async entrar(email, pass) {
      const r = await fetch(base + '/auth/v1/token?grant_type=password', { method: 'POST', headers: { apikey: C.supabaseKey, ...J }, body: JSON.stringify({ email, password: pass }) });
      if (!r.ok) await falla(r); guardarSes(await r.json()); miN = null; return { email };
    },
    async registrar(email, pass, nombre) {
      const r = await fetch(base + '/auth/v1/signup', { method: 'POST', headers: { apikey: C.supabaseKey, ...J }, body: JSON.stringify({ email, password: pass }) });
      if (!r.ok) await falla(r); const j = await r.json();
      if (!j.access_token) throw new Error('Cuenta creada. Confirma tu correo y luego inicia sesión.');
      guardarSes(j); miN = null;
      await sb.guardarNegocio({ nombre: nombre || email.split('@')[0] }); return { email };
    },
    async salir() { try { await api('/auth/v1/logout', { method: 'POST' }); } catch {} guardarSes(null); miN = null; },
    async miNegocio() {
      if (miN) return miN;
      const uidU = ses?.user?.id; if (!uidU) throw new Error('Sin sesión');
      miN = (await api('/rest/v1/negocios?select=*&user_id=eq.' + uidU + '&limit=1'))[0] || null; return miN;
    },
    async guardarNegocio(n) {
      const actual = await sb.miNegocio().catch(() => null);
      if (!actual) {
        const slug = slugify(n.slug || n.nombre) + '-' + Math.random().toString(36).slice(2, 6);
        const r = await api('/rest/v1/negocios', { method: 'POST', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify({ user_id: ses.user.id, slug, ...n }) });
        return (miN = r[0]);
      }
      const r = await api('/rest/v1/negocios?id=eq.' + actual.id, { method: 'PATCH', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify(n) });
      return (miN = r[0]);
    },
    async borrarNegocio() {
      const n = await sb.miNegocio(); if (!n) return;
      const v = await sb.vehiculos(); await sb.quitarFotos(v.flatMap(x => x.fotos || []));
      await api('/rest/v1/negocios?id=eq.' + n.id, { method: 'DELETE' }); // borra también sus vehículos (cascade)
      await sb.salir();
    },
    async vehiculos() { const n = await sb.miNegocio(); return n ? api('/rest/v1/vehiculos?select=*&order=orden.asc&negocio_id=eq.' + n.id) : []; },
    async guardarVehiculo(v) {
      const n = await sb.miNegocio(); const x = { ...v, negocio_id: n.id };
      if (!x.id) { delete x.id; const lista = await sb.vehiculos(); x.orden = lista.length ? Math.max(...lista.map(o => o.orden)) + 1 : 0; }
      const r = x.id
        ? await api('/rest/v1/vehiculos?id=eq.' + x.id, { method: 'PATCH', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify(x) })
        : await api('/rest/v1/vehiculos', { method: 'POST', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify(x) });
      return r[0];
    },
    async borrarVehiculo(id, fotos) { await api('/rest/v1/vehiculos?id=eq.' + id, { method: 'DELETE' }); if (fotos) sb.quitarFotos(fotos); },
    async subirFoto(ref, file) {
      const n = await sb.miNegocio(); const id = uid().slice(0, 8);
      const g = await procesar(file, 1200, .82), t = await procesar(file, 480, .78);
      const rutaG = `${n.id}/${slugify(ref)}/${id}.${ext(g)}`, rutaT = `${n.id}/${slugify(ref)}/${id}-t.${ext(t)}`;
      for (const [ruta, b] of [[rutaG, g], [rutaT, t]]) await api('/storage/v1/object/fotos/' + ruta, { method: 'POST', headers: { 'Content-Type': b.type, 'cache-control': 'max-age=31536000' }, body: b });
      return { g: pub(rutaG), t: pub(rutaT) };
    },
    async subirPerfil(file) {
      const n = await sb.miNegocio(); const b = await procesar(file, 320, .85); const ruta = `${n.id}/perfil-${Date.now().toString(36)}.${ext(b)}`;
      await api('/storage/v1/object/fotos/' + ruta, { method: 'POST', headers: { 'Content-Type': b.type }, body: b }); return pub(ruta);
    },
    async quitarFotos(fotos) {
      const rutas = fotos.flatMap(f => [f.g, f.t]).filter(u => u && u.includes('/object/public/fotos/')).map(u => decodeURIComponent(u.split('/object/public/fotos/')[1]));
      if (rutas.length) try { await api('/storage/v1/object/fotos', { method: 'DELETE', headers: J, body: JSON.stringify({ prefixes: rutas }) }); } catch {}
    },
    enlace(slug) { return 'index.html?n=' + slug; },
  };

  window.Store = SB ? sb : demo;

  const MARCAS = [['#d7192a','Rojo'],['#1d4ed8','Azul'],['#0e7c6b','Verde azulado'],['#7c3aed','Violeta'],['#db2777','Rosa'],['#ea580c','Naranja'],['#a16207','Dorado'],['#3f3f46','Grafito']];
  const FUENTES = {
    moderna: { n: 'Moderna', d: 'La actual: fuerte y limpia' },
    elegante: { n: 'Elegante', d: 'Títulos con serif', h: 'Playfair Display', b: 'Inter', g: 'Playfair+Display:wght@600;800&family=Inter:wght@400;500;600;700' },
    deportiva: { n: 'Deportiva', d: 'Compacta y potente', h: 'Oswald', b: 'Inter', g: 'Oswald:wght@500;700&family=Inter:wght@400;500;600;700' },
    clasica: { n: 'Clásica', d: 'Serif tradicional', h: 'Merriweather', b: 'Merriweather', g: 'Merriweather:wght@400;700;900' }
  };
  const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
  const hex = a => '#' + a.map(v => Math.round(v).toString(16).padStart(2, '0')).join('');
  const lum = a => { const f = a.map(v => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }); return 0.2126 * f[0] + 0.7152 * f[1] + 0.0722 * f[2]; };
  const contr = (a, b) => { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };
  const mezcla = (a, b, p) => a.map((v, i) => v + (b[i] - v) * p);
  function coloresMarca(h) {
    const base = rgb(h), blanco = [255, 255, 255], negro = [0, 0, 0], osc = [15, 16, 18];
    let l = base; for (let p = 0; contr(l, blanco) < 4.5 && p < 1; p += 0.04) l = mezcla(base, negro, p);
    let d = base; for (let p = 0; contr(d, osc) < 5 && p < 1; p += 0.04) d = mezcla(base, blanco, p);
    return { l: hex(l), d: hex(d) };
  }
  function aplicarMarca(n) {
    n = n || {};
    let st = document.getElementById('marca-css');
    if (!st) { st = document.createElement('style'); st.id = 'marca-css'; document.head.appendChild(st); }
    let css = '';
    if (/^#[0-9a-f]{6}$/i.test(n.color_marca || '')) { const c = coloresMarca(n.color_marca); css += ':root{--red:' + c.l + ';--red-ink:light-dark(' + c.l + ',' + c.d + ')}'; }
    const f = FUENTES[n.fuente];
    if (f && f.g) {
      let lk = document.getElementById('marca-font');
      if (!lk) { lk = document.createElement('link'); lk.id = 'marca-font'; lk.rel = 'stylesheet'; document.head.appendChild(lk); }
      lk.href = 'https://fonts.googleapis.com/css2?family=' + f.g + '&display=swap';
      css += ":root{--fh:'" + f.h + "';--fb:'" + f.b + "'}";
    }
    st.textContent = css;
  }
  
  function vigencia(n, producto) {
    if (!n || !n.activo_hasta) return null;
    const dias = Math.ceil((new Date(n.activo_hasta) - Date.now()) / 864e5), prueba = n.plan !== 'activo';
    let estado, texto;
    if (n.plan === 'pausado' || dias <= -3) { estado = 'pausa'; texto = 'Tu página está en pausa por vencimiento. Tus datos están guardados y todo se reactiva apenas renueves.'; }
    else if (dias <= 0) { estado = 'gracia'; texto = 'Tu plan venció. Tu página se pausa en ' + (3 + dias) + (3 + dias === 1 ? ' día' : ' días') + ' si no renuevas.'; }
    else if (dias <= 7) { estado = 'pronto'; texto = (prueba ? 'Tu prueba gratis termina' : 'Tu plan vence') + ' en ' + dias + (dias === 1 ? ' día.' : ' días.'); }
    else if (prueba) { estado = 'prueba'; texto = 'Prueba gratis: te quedan ' + dias + ' días.'; }
    else return { estado: 'ok', dias };
    const wa = 'https://wa.me/' + ((C && C.contactoWa) || '573127921501') + '?text=' + encodeURIComponent('Hola, quiero renovar mi ' + producto + ' (' + (n.nombre || '') + ')');
    return { estado, dias, texto, wa };
  }
  window.Store.util = { slugify, num, LIM, hoy, aplicarMarca, vigencia, MARCAS, FUENTES };
})();
