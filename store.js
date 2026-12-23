/* Capa de datos del catálogo. Dos motores con la misma interfaz:
   · demo      → localStorage (sin servidor, para probar)
   · supabase  → PostgREST + Auth + Storage por fetch (sin librerías)            */
(() => {
  const C = window.CFG || {};
  /* ?demo=1 → demostración en el navegador (sin cuenta), aunque haya Supabase configurado */
  const FD = new URLSearchParams(location.search).has('demo');
  const SB = !!(C.supabaseUrl && C.supabaseKey) && !FD;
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
  const KD = 'catalogo-demo-v3';
  const LIMV = { esencial: 50, negocio: 300, pro: Infinity }, LIMA = { esencial: 3, negocio: 5, pro: 15 };
  const dia = (d, n) => { const x = new Date(Date.now() - n * 864e5); x.setHours(11, 0, 0, 0); return x.toISOString(); };
  const semilla0 = () => ({
    sesion: false, sesionEmail: '', nivel: 'pro',
    asesores: [{ id: 'as1', nombre: 'Laura Gómez', cargo: 'Asesora comercial', whatsapp: '573001111111', activo: true, orden: 0 }, { id: 'as2', nombre: 'Andrés Ríos', cargo: 'Asesor comercial', whatsapp: '573002222222', activo: true, orden: 1 }],
    equipo: [{ asesor_id: 'as2', email: 'andres@demo.co' }], comisiones: { as1: 2, as2: 1.5 },
    negocio: { id: 'n1', slug: C.slug || 'demo', nombre: 'AutoMax Cali', cargo: 'Asesora comercial · Usados certificados', ciudad: 'Cali', telefono: '300 000 0000', whatsapp: '573000000000', correo: '', instagram: '', horario: 'Lun a sáb · 8 am a 6 pm', direccion: '', foto_url: '', destacado: 'ABC123', color_marca: '', fuente: 'moderna', plan: 'prueba', activo_hasta: new Date(Date.now() + 12 * 864e5).toISOString(), ejemplo: true },
    vehiculos: [
      { id: 'v1', ref: 'ABC123', marca: 'Kia', modelo: 'Sportage Zenith', tipo: 'SUV', color: 'Gris', anio: 2023, km: 24000, precio: 118000000, transmision: 'Automática', combustible: 'Gasolina', motor: '2.0', traccion: '4x2', vendido: false, oculto: false, orden: 0, fotos: [] },
      { id: 'v2', ref: 'DEF456', marca: 'Mazda', modelo: 'Mazda 3 Touring', tipo: 'Sedán', color: 'Rojo', anio: 2022, km: 38000, precio: 86500000, transmision: 'Automática', combustible: 'Gasolina', motor: '2.0', traccion: '4x2', vendido: false, oculto: false, orden: 1, fotos: [] },
      { id: 'v3', ref: 'GHI789', marca: 'Renault', modelo: 'Kwid', tipo: 'Hatchback', color: 'Blanco', anio: 2021, km: 52000, precio: 41000000, transmision: 'Mecánica', combustible: 'Gasolina', motor: '1.0', traccion: '4x2', vendido: true, oculto: false, orden: 2, fotos: [] },
    ],
  });
  const semilla = () => {
    const d = semilla0();
    d.vehiculos.forEach((v, i) => { v.asesor_id = i % 2 ? 'as2' : 'as1'; });
    [['JKL012', 'Chevrolet', 'Onix', 52000000, 'as1', 2], ['MNO345', 'Toyota', 'Corolla Cross', 98000000, 'as2', 5], ['PQR678', 'Hyundai', 'Tucson', 112000000, 'as1', 9], ['STU901', 'Nissan', 'Kicks', 74000000, 'as2', 14], ['VWX234', 'Ford', 'Fiesta', 38000000, 'as1', 18]]
      .forEach(([ref, marca, modelo, precio, as, n], i) => d.vehiculos.push({ id: 'vs' + i, ref, marca, modelo, tipo: '', color: '', anio: 2020, km: 40000, precio, transmision: '', combustible: '', motor: '', traccion: '', nota: '', vendido: true, oculto: false, orden: 10 + i, fotos: [], asesor_id: as, vendido_en: dia(0, n) }));
    return d;
  };
  const leerD = () => { try { return JSON.parse(localStorage.getItem(KD)) || semilla(); } catch { return semilla(); } };
  const guardarD = d => { try { localStorage.setItem(KD, JSON.stringify(d)); } catch (e) { throw new Error('El navegador se quedó sin espacio de prueba. Borra fotos o usa Supabase para guardar de verdad.'); } };

  const calcResumen = (d, desde, hasta, mi) => {
    const nv = d.nivel || 'pro', pro = nv === 'pro';
    if (nv === 'esencial') throw new Error('Las ventas por asesor están disponibles desde el plan Negocio.');
    const dd = x => x ? new Date(x).toISOString().slice(0, 10) : null;
    const V = d.vehiculos.filter(v => !mi || v.asesor_id === mi);
    const A = d.asesores.filter(a => !mi || a.id === mi).map(a => ({ id: a.id, nombre: a.nombre, pct: pro ? (d.comisiones[a.id] || 0) : 0 }));
    if (!mi) A.push({ id: null, nombre: 'Sin asesor asignado', pct: 0 });
    const por = A.map(a => {
      const mine = V.filter(v => (v.asesor_id || null) === a.id), vend = mine.filter(v => v.vendido && dd(v.vendido_en) >= desde && dd(v.vendido_en) <= hasta);
      const disp = mine.filter(v => !v.vendido && !v.oculto), val = vend.reduce((t, v) => t + (v.precio || 0), 0);
      return { asesor_id: a.id, nombre: a.nombre, disponibles: disp.length, valor_disponible: disp.reduce((t, v) => t + (v.precio || 0), 0), vendidos: vend.length, valor_vendido: val,
        vendidos_total: mine.filter(v => v.vendido).length, comision_pct: a.pct, comision: pro ? Math.round(val * a.pct / 100) : 0 };
    }).sort((a, b) => b.valor_vendido - a.valor_vendido || a.nombre.localeCompare(b.nombre));
    const sum = k => por.reduce((t, x) => t + x[k], 0), dias = {};
    V.filter(v => v.vendido && dd(v.vendido_en) >= desde && dd(v.vendido_en) <= hasta).forEach(v => { const k = dd(v.vendido_en); (dias[k] = dias[k] || { dia: k, valor: 0, vendidos: 0 }); dias[k].valor += v.precio || 0; dias[k].vendidos++; });
    return { nivel: nv, estimado: true, total: { disponibles: sum('disponibles'), valor_disponible: sum('valor_disponible'), vendidos: sum('vendidos'), valor_vendido: sum('valor_vendido'), vendidos_total: sum('vendidos_total'), comision: sum('comision') },
      por_asesor: por, por_dia: Object.values(dias).sort((a, b) => a.dia.localeCompare(b.dia)) };
  };

  const demo = {
    modo: 'demo',
    async publico() { const d = leerD(); return { negocio: d.negocio, vehiculos: d.vehiculos.filter(v => !v.oculto), asesores: d.asesores.filter(a => a.activo) }; },
    async sesion() { return leerD().sesion ? { email: 'demo@catalogo.local' } : null; },
    async entrar(email) { const d = leerD(); d.sesion = true; d.sesionEmail = String(email || '').trim().toLowerCase(); guardarD(d); return { email: d.sesionEmail || 'demo@catalogo.local' }; },
    async registrar(e, p, nombre) { return demo.entrar(e, p); },
    async registrarEquipo(e, p) { throw new Error('En el demo entra con andres@demo.co para ver la vista de un asesor.'); },
    async recuperar() { throw new Error('En el demo no hay recuperación de contraseña.'); },
    async salir() { const d = leerD(); d.sesion = false; d.sesionEmail = ''; guardarD(d); },
    async miNegocio() { return leerD().negocio; },
    async guardarNegocio(n) { const d = leerD(); d.negocio = { ...d.negocio, ...n }; guardarD(d); return d.negocio; },
    async borrarNegocio() { const d = semilla(); d.vehiculos = []; d.negocio = { ...d.negocio, nombre: '', cargo: '', telefono: '', whatsapp: '', foto_url: '', destacado: '', ejemplo: false }; d.sesion = false; guardarD(d); },
    async vehiculos() { const d = leerD(), r = await demo.rol(); return d.vehiculos.filter(v => r.rol !== 'staff' || v.asesor_id === r.asesor_id).sort((a, b) => a.orden - b.orden); },
    async guardarVehiculo(v) {
      const d = leerD(); const x = { ...v };
      if (d.vehiculos.some(o => o.ref.toLowerCase() === x.ref.toLowerCase() && o.id !== x.id)) throw new Error('Ya tienes un vehículo con esa placa o referencia.');
      const r = await demo.rol(); if (r.rol === 'staff') x.asesor_id = r.asesor_id;
      if (!x.id) {
        const lim = LIMV[d.nivel || 'pro']; if (d.vehiculos.length >= lim) throw new Error('Tu plan permite hasta ' + lim + ' vehículos. Sube de plan para agregar más.');
        x.id = uid(); x.orden = d.vehiculos.length ? Math.max(...d.vehiculos.map(o => o.orden)) + 1 : 0; if (x.vendido) x.vendido_en = hoy(); d.vehiculos.push(x);
      } else d.vehiculos = d.vehiculos.map(o => { if (o.id !== x.id) return o; const y = { ...o, ...x }; if (y.vendido && !o.vendido) y.vendido_en = hoy(); else if (!y.vendido) y.vendido_en = null; else y.vendido_en = o.vendido_en; return y; });
      guardarD(d); return x;
    },
    async borrarVehiculo(id) { const d = leerD(); d.vehiculos = d.vehiculos.filter(o => o.id !== id); guardarD(d); },
    async subirFoto(ref, file) {
      const g = await aDataUrl(await procesar(file, 900, .72)), t = await aDataUrl(await procesar(file, 360, .7));
      return { g, t };
    },
    async subirPerfil(file) { return aDataUrl(await procesar(file, 320, .8)); },
    async quitarFotos() {},
    /* plan, asesores, cuentas y ventas */
    async rol() {
      const d = leerD(), nv = d.nivel || 'pro', em = d.sesionEmail || '';
      const eq = d.equipo.find(e => e.email === em);
      if (eq && em) {
        if (nv === 'esencial') return { rol: null, sin_acceso: true };
        const a = d.asesores.find(x => x.id === eq.asesor_id); return { rol: 'staff', asesor_id: a.id, asesor_nombre: a.nombre, nivel: nv, negocio_id: d.negocio.id };
      }
      return { rol: 'dueno', negocio_id: d.negocio.id, nivel: nv, nivel_base: nv, plan: 'demo', activo_hasta: null };
    },
    async cambiarNivelDemo(n) { const d = leerD(); d.nivel = n; guardarD(d); },
    async pagar() { throw new Error('En la demostración no se cobra. En tu panel real este botón abre el pago seguro de Wompi.'); },
    async asesores() { return leerD().asesores.slice().sort((a, b) => a.orden - b.orden); },
    async guardarAsesor(a) {
      const d = leerD(), x = { ...a };
      if (!x.id) { const lim = LIMA[d.nivel || 'pro']; if (d.asesores.length >= lim) throw new Error('Tu plan permite hasta ' + lim + ' asesor(es). Sube de plan para agregar más.'); x.id = uid(); x.orden = d.asesores.length; x.activo = x.activo !== false; d.asesores.push(x); }
      else d.asesores = d.asesores.map(o => o.id === x.id ? { ...o, ...x } : o);
      guardarD(d); return x;
    },
    async borrarAsesor(id) { const d = leerD(); d.asesores = d.asesores.filter(a => a.id !== id); d.equipo = d.equipo.filter(e => e.asesor_id !== id); delete d.comisiones[id]; d.vehiculos.forEach(v => { if (v.asesor_id === id) v.asesor_id = null; }); guardarD(d); },
    async equipo() { return leerD().equipo.slice(); },
    async guardarEquipo(asesor_id, email) {
      const d = leerD(); email = String(email || '').trim().toLowerCase();
      if (d.nivel === 'esencial') throw new Error('Las cuentas propias están disponibles desde el plan Negocio.');
      d.equipo = d.equipo.filter(e => e.asesor_id !== asesor_id); if (email) d.equipo.push({ asesor_id, email }); guardarD(d);
    },
    async comisiones() { const c = leerD().comisiones; return Object.keys(c).map(k => ({ asesor_id: k, pct: c[k] })); },
    async guardarComision(asesor_id, pct) { const d = leerD(); d.comisiones[asesor_id] = Number(pct) || 0; guardarD(d); },
    async resumen(desde, hasta) { const d = leerD(), r = await demo.rol(); return calcResumen(d, desde, hasta, r.rol === 'staff' ? r.asesor_id : null); },
    enlace() { return 'index.html?demo=1'; },
    reiniciar() { localStorage.removeItem(KD); },
  };

  /* ─────────── MODO SUPABASE ─────────── */
  const KS = 'catalogo-sb-sesion';
  let ses = null; try { ses = JSON.parse(localStorage.getItem(KS)); } catch {}
  const guardarSes = s => { ses = s; s ? localStorage.setItem(KS, JSON.stringify(s)) : localStorage.removeItem(KS); };
  const H = (auth, extra) => ({ apikey: C.supabaseKey, Authorization: 'Bearer ' + (auth && ses ? ses.access_token : C.supabaseKey), ...extra });

  /* Enlaces de los correos (confirmar cuenta / recuperar clave): llegan con el token en el # de la URL */
  const volver = () => location.origin + location.pathname.replace(/[^/]*$/, '') + 'panel.html';
  let hashP = null, recup = false, recTok = null;
  (() => {
    const h = location.hash; if (!/access_token=|error_code=|token_hash=/.test(h)) return;
    const q = new URLSearchParams(h.slice(1)); history.replaceState(null, '', location.pathname + location.search);
    if (!q.get('access_token') && !q.get('token_hash')) { window.__authError = 'El enlace ya no es válido o venció. Pide uno nuevo desde «Olvidé mi contraseña» o vuelve a registrarte.'; return; }
    recup = q.get('type') === 'recovery';
    hashP = (async () => {
      try {
        if (q.get('token_hash')) { /* enlace propio del correo: se valida aquí, sin pasar por supabase.co */
          const v = await fetch(base + '/auth/v1/verify', { method: 'POST', headers: { apikey: C.supabaseKey, 'Content-Type': 'application/json' }, body: JSON.stringify({ type: recup ? 'recovery' : 'email', token_hash: q.get('token_hash') }) });
          if (!v.ok) throw 0;
          const j = await v.json(); if (!j.access_token) throw 0;
          q.set('access_token', j.access_token); q.set('refresh_token', j.refresh_token || ''); q.set('expires_in', String(j.expires_in || 3600)); if (j.expires_at) q.set('expires_at', String(j.expires_at));
        }
        const t = q.get('access_token');
        const r = await fetch(base + '/auth/v1/user', { headers: { apikey: C.supabaseKey, Authorization: 'Bearer ' + t } });
        if (!r.ok) throw 0;
        const yo = await r.json(); /* desde el portal Mi cuenta (sso): si este panel ya tenía la sesión de esta misma persona, se conserva */
        if (!(q.get('sso') && ses && ses.refresh_token && ses.user && ses.user.id === yo.id)) guardarSes({ access_token: t, refresh_token: q.get('refresh_token') || '', expires_at: Number(q.get('expires_at')) || Math.floor(Date.now() / 1000) + Number(q.get('expires_in') || 3600), token_type: 'bearer', user: yo });
        if (recup) recTok = t;
        if (recup) document.addEventListener('DOMContentLoaded', clavePide); if (recup && document.readyState !== 'loading') clavePide();
      } catch { window.__authError = 'El enlace ya no es válido o venció. Pide uno nuevo desde «Olvidé mi contraseña».'; setTimeout(() => { const e = document.getElementById('lErr'); if (e) e.textContent = window.__authError; }, 600); }
    })();
  })();
  document.addEventListener('DOMContentLoaded', () => { if (window.__authError) setTimeout(() => { const e = document.getElementById('lErr'); if (e) e.textContent = window.__authError; }, 400); });
  function clavePide() {
    if (document.getElementById('npw')) return;
    const d = document.createElement('dialog'); d.id = 'npw';
    d.style.cssText = 'border:0;border-radius:16px;padding:22px;max-width:360px;width:calc(100% - 32px);font:inherit';
    d.innerHTML = '<form method="dialog" style="display:grid;gap:12px"><h2 style="margin:0;font-size:20px">Crea tu nueva contraseña</h2><p style="margin:0;font-size:14px;opacity:.75">Escribe la contraseña con la que vas a entrar de ahora en adelante.</p><input id="npwIn" type="password" autocomplete="new-password" minlength="8" placeholder="Mínimo 8 caracteres" style="padding:12px;border:1px solid #8888;border-radius:10px;font:inherit;background:transparent;color:inherit"><div id="npwErr" style="color:#c0392b;font-size:13px;min-height:16px"></div><button id="npwGo" type="submit" style="padding:12px;border:0;border-radius:10px;background:#c0262d;color:#fff;font:inherit;font-weight:700;cursor:pointer">Guardar contraseña</button></form>';
    document.body.appendChild(d); d.addEventListener('cancel', e => e.preventDefault()); d.showModal();
    d.querySelector('form').onsubmit = async e => {
      e.preventDefault(); const p = document.getElementById('npwIn').value, er = document.getElementById('npwErr');
      if (p.length < 8) { er.textContent = 'Usa al menos 8 caracteres.'; return; }
      const tok = recTok || (ses && ses.access_token); if (!tok) { er.textContent = 'El enlace ya no es válido. Pide uno nuevo desde «Olvidé mi contraseña».'; return; }
      const b = document.getElementById('npwGo'); b.disabled = true; b.textContent = 'Guardando…';
      try {
        const r = await fetch(base + '/auth/v1/user', { method: 'PUT', headers: { apikey: C.supabaseKey, Authorization: 'Bearer ' + tok, 'Content-Type': 'application/json' }, body: JSON.stringify({ password: p }) });
        if (!r.ok) { let m = ''; try { const j = await r.json(); m = j.msg || j.message || ''; } catch {} if (/different from the old/i.test(m)) m = 'Usa una contraseña distinta a la anterior.'; else if (m) m = 'No se pudo guardar: ' + m; er.textContent = m || 'No se pudo guardar. Pide un enlace nuevo.'; b.disabled = false; b.textContent = 'Guardar contraseña'; return; }
      } catch { er.textContent = 'Sin conexión. Inténtalo de nuevo.'; b.disabled = false; b.textContent = 'Guardar contraseña'; return; }
      recTok = null; d.querySelector('form').innerHTML = '<h2 style="margin:0;font-size:20px">Contraseña guardada</h2><p style="margin:0;font-size:14px;opacity:.75">Ya puedes entrar con tu correo y la nueva contraseña.</p><button type="button" id="npwOk" style="padding:12px;border:0;border-radius:10px;background:#c0262d;color:#fff;font:inherit;font-weight:700;cursor:pointer">Continuar</button>';
      document.getElementById('npwOk').onclick = () => { d.close(); d.remove(); location.reload(); };
    };
  }
  async function falla(r) {
    let m = ''; try { const j = await r.json(); m = j.msg || j.message || j.error_description || j.error || ''; } catch {}
    throw new Error(traducir(m) || 'Error ' + r.status);
  }
  const traducir = m => ({
    'Invalid login credentials': 'Correo o contraseña incorrectos.',
    'Email not confirmed': 'Falta confirmar tu correo. Revisa tu bandeja de entrada.',
    'User already registered': 'Ese correo ya tiene cuenta.',
  }[m] || (/cat_equipo_email/i.test(m) ? 'Ese correo ya está asignado a otro asesor.' : /duplicate key.*ref/i.test(m) ? 'Ya tienes un vehículo con esa placa o referencia.' : m));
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
  let miN = null, miRol = null;
  const reset = () => { miN = null; miRol = null; };

  const sb = {
    modo: 'supabase',
    async publico(slug) {
      const n = (await api('/rest/v1/negocios?select=*&slug=eq.' + encodeURIComponent(slug) + '&publicado=eq.true&limit=1', {}, false))[0];
      if (!n) return { negocio: null, vehiculos: [] };
      const v = await api('/rest/v1/vehiculos?select=*&oculto=eq.false&order=orden.asc&negocio_id=eq.' + n.id, {}, false);
      const as = await api('/rest/v1/cat_asesores?select=id,nombre,cargo,whatsapp,orden&activo=eq.true&order=orden.asc&negocio_id=eq.' + n.id, {}, false).catch(() => []);
      return { negocio: n, vehiculos: v, asesores: as };
    },
    async sesion() { if (hashP) await hashP; if (!ses) return null; if (ses.expires_at && ses.expires_at * 1000 < Date.now() + 30000 && !(await refrescar())) return null; return ses ? { email: ses.user?.email || '' } : null; },
    async entrar(email, pass) {
      const r = await fetch(base + '/auth/v1/token?grant_type=password', { method: 'POST', headers: { apikey: C.supabaseKey, ...J }, body: JSON.stringify({ email, password: pass }) });
      if (!r.ok) await falla(r); guardarSes(await r.json()); reset(); return { email };
    },
    async registrar(email, pass, nombre, persona) {
      const r = await fetch(base + '/auth/v1/signup?redirect_to=' + encodeURIComponent(volver()), { method: 'POST', headers: { apikey: C.supabaseKey, ...J }, body: JSON.stringify({ email, password: pass, data: { nombre: persona || '', negocio: nombre || '' } }) });
      if (!r.ok) await falla(r); const j = await r.json();
      if (!j.access_token) throw new Error('Cuenta creada. Confirma tu correo y luego inicia sesión.');
      guardarSes(j); reset();
      await sb.guardarNegocio({ nombre: nombre || email.split('@')[0] }); return { email };
    },
    async salir() { if (!recTok) try { await api('/auth/v1/logout', { method: 'POST' }); } catch {} guardarSes(null); reset(); },
    async miNegocio() {
      if (miN) return miN;
      const uidU = ses?.user?.id; if (!uidU) throw new Error('Sin sesión');
      const r = await sb.rol();
      miN = r.rol === 'staff'
        ? (await api('/rest/v1/negocios?select=*&id=eq.' + r.negocio_id + '&limit=1'))[0] || null
        : (await api('/rest/v1/negocios?select=*&user_id=eq.' + uidU + '&limit=1'))[0] || null;
      /* Cuenta confirmada por correo: crea el negocio con el nombre que puso al registrarse */
      const md = ses.user?.user_metadata || {};
      if (!miN && r.rol !== 'staff' && md.negocio && !sb._creando) { sb._creando = true; try { await sb.guardarNegocio({ nombre: md.negocio }); } catch {} finally { sb._creando = false; } }
      return miN;
    },
    async guardarNegocio(n) {
      const actual = await sb.miNegocio().catch(() => null);
      if (!actual) {
        const slug = slugify(n.slug || n.nombre) + '-' + Math.random().toString(36).slice(2, 6);
        const r = await api('/rest/v1/negocios', { method: 'POST', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify({ user_id: ses.user.id, slug, ...n }) });
        miRol = null; return (miN = r[0]);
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
    async vehiculos() { const n = await sb.miNegocio(); if (!n) return []; const r = await sb.rol(); return api('/rest/v1/vehiculos?select=*&order=orden.asc&negocio_id=eq.' + n.id + (r.rol === 'staff' ? '&asesor_id=eq.' + r.asesor_id : '')); },
    async guardarVehiculo(v) {
      const n = await sb.miNegocio(); const x = { ...v, negocio_id: n.id }; const rl = await sb.rol(); if (rl.rol === 'staff') x.asesor_id = rl.asesor_id;
      delete x.vendido_en; if (x.asesor_id === '') x.asesor_id = null;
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
async registrarEquipo(email, pass) {
      const r = await fetch(base + '/auth/v1/signup?redirect_to=' + encodeURIComponent(volver()), { method: 'POST', headers: { apikey: C.supabaseKey, ...J }, body: JSON.stringify({ email, password: pass }) });
      if (!r.ok) await falla(r); const j = await r.json();
      if (!j.access_token) throw new Error('Cuenta creada. Confirma tu correo (revisa tu bandeja) y luego inicia sesión.');
      guardarSes(j); reset(); return { email };
    },
    async recuperar(email) {
      const r = await fetch(base + '/auth/v1/recover?redirect_to=' + encodeURIComponent(volver()), { method: 'POST', headers: { apikey: C.supabaseKey, ...J }, body: JSON.stringify({ email }) });
      if (!r.ok) await falla(r);
    },
    /* plan, asesores, cuentas y ventas */
    /* Pago con Wompi: la función de Supabase pone el precio y firma; aquí solo se abre el checkout */
    async pagar(slug, nivel, periodo) {
      const r = await fetch(base + '/functions/v1/wompi-firma', { method: 'POST', headers: { apikey: C.supabaseKey, Authorization: 'Bearer ' + C.supabaseKey, 'Content-Type': 'application/json' }, body: JSON.stringify({ producto: 'catalogo', slug, nivel, periodo }) });
      let j = {}; try { j = await r.json(); } catch {}
      if (!r.ok || !j.signature) throw new Error(j.error || 'No se pudo iniciar el pago. Inténtalo de nuevo.');
      const q = [['public-key', j.publicKey], ['currency', j.currency], ['amount-in-cents', String(j.amountInCents)], ['reference', j.reference], ['signature:integrity', j.signature], ['redirect-url', volver() + '?pago=1']];
      location.href = 'https://checkout.wompi.co/p/?' + q.map(([k, v]) => k + '=' + encodeURIComponent(v)).join('&');
    },
    async rol() { if (miRol) return miRol; miRol = await api('/rest/v1/rpc/cat_mi_rol', { method: 'POST', headers: J, body: '{}' }); return miRol; },
    async asesores() { const n = await sb.miNegocio(); return n ? api('/rest/v1/cat_asesores?select=*&order=orden.asc&negocio_id=eq.' + n.id) : []; },
    async guardarAsesor(a) {
      const n = await sb.miNegocio(); const x = { nombre: a.nombre, cargo: a.cargo || '', whatsapp: a.whatsapp || '', activo: a.activo !== false, negocio_id: n.id };
      if (a.id) { const r = await api('/rest/v1/cat_asesores?id=eq.' + a.id, { method: 'PATCH', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify(x) }); return r[0]; }
      const l = await sb.asesores(); x.orden = l.length ? Math.max(...l.map(o => o.orden)) + 1 : 0;
      const r = await api('/rest/v1/cat_asesores', { method: 'POST', headers: { ...J, Prefer: 'return=representation' }, body: JSON.stringify(x) }); return r[0];
    },
    async borrarAsesor(id) { await api('/rest/v1/cat_asesores?id=eq.' + id, { method: 'DELETE' }); },
    async equipo() { const n = await sb.miNegocio(); return n ? api('/rest/v1/cat_equipo?select=asesor_id,email&negocio_id=eq.' + n.id) : []; },
    async guardarEquipo(asesor_id, email) {
      const n = await sb.miNegocio(); email = String(email || '').trim().toLowerCase();
      if (!email) { await api('/rest/v1/cat_equipo?asesor_id=eq.' + asesor_id, { method: 'DELETE' }); return; }
      await api('/rest/v1/cat_equipo?on_conflict=asesor_id', { method: 'POST', headers: { ...J, Prefer: 'resolution=merge-duplicates,return=minimal' }, body: JSON.stringify({ negocio_id: n.id, asesor_id, email }) });
    },
    async comisiones() { const n = await sb.miNegocio(); return n ? api('/rest/v1/cat_comisiones?select=asesor_id,pct&negocio_id=eq.' + n.id) : []; },
    async guardarComision(asesor_id, pct) {
      const n = await sb.miNegocio();
      await api('/rest/v1/cat_comisiones?on_conflict=asesor_id', { method: 'POST', headers: { ...J, Prefer: 'resolution=merge-duplicates,return=minimal' }, body: JSON.stringify({ negocio_id: n.id, asesor_id, pct: Number(pct) || 0 }) });
    },
    async resumen(desde, hasta) { return api('/rest/v1/rpc/cat_resumen', { method: 'POST', headers: J, body: JSON.stringify({ p_desde: desde, p_hasta: hasta }) }); },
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
    const wa = 'https://wa.me/' + ((C && C.contactoWa) || '573236803369') + '?text=' + encodeURIComponent('Hola, quiero renovar mi ' + producto + ' (' + (n.nombre || '') + ')');
    return { estado, dias, texto, wa };
  }
  window.Store.util = { slugify, num, LIM, hoy, aplicarMarca, vigencia, MARCAS, FUENTES };
})();
