// ─────────────────────────────────────────────────────────────
//  CONFIGURACIÓN — se edita una sola vez por instalación.
//  · Si supabaseUrl está vacío, todo corre en MODO DEMO (los datos viven
//    en el navegador, sirve para probar el panel sin servidor).
//  · supabaseKey es la clave "anon / publishable": está hecha para ser pública.
//    NUNCA pongas aquí la clave "service_role".
// ─────────────────────────────────────────────────────────────
window.CFG = {
  supabaseUrl: '',          // https://xxxx.supabase.co
  supabaseKey: '',          // clave anon (publishable)
  slug: 'demo',             // negocio que muestra index.html (también se puede abrir con ?n=otro-slug)
  permitirRegistro: false,  // true = el panel muestra "Crear cuenta" (déjalo en false en producción)
  marca: 'Catálogo',        // nombre del producto en el panel
};
