# Catálogo de vehículos · multi‑cliente con panel

Catálogo web para asesores y vendedores de vehículos. Cada cliente entra a **`panel.html`**, agrega y edita sus vehículos con fotos, marca vendidos, oculta y cambia sus datos de contacto. El público ve el resultado en **`index.html`**.

Sitio estático (HTML + JS, sin librerías) que se publica en GitHub Pages. Los datos viven en **Supabase** (plan gratis alcanza para empezar).

## Archivos

| Archivo | Qué es |
|---|---|
| `index.html` | Catálogo público: filtros, ficha con galería, zoom, WhatsApp por vehículo. |
| `panel.html` | Panel del cliente: acceso, vehículos, fotos, perfil, enlace para compartir. |
| `store.js` | Capa de datos. Modo **demo** (en el navegador) o **Supabase**. |
| `config.js` | Lo único que se edita por instalación. |
| `supabase/schema.sql` | Tablas, reglas de seguridad por negocio y bucket de fotos. |

## Probarlo ya (modo demo)

Con `config.js` vacío todo funciona sin servidor: abre `panel.html`, entra con cualquier correo, agrega vehículos y mira `index.html`. Los datos quedan solo en ese navegador.

## Ponerlo en producción (Supabase)

1. Crear un proyecto en supabase.com (gratis).
2. **SQL Editor** → pegar todo `supabase/schema.sql` → *Run*.
3. **Authentication → Sign In / Providers → Email**: dejar activo; desactiva *Allow new users to sign up* para que solo entren clientes que tú crees.
4. **Project Settings → API**: copiar *Project URL* y la clave **anon / publishable** en `config.js`.
   Nunca uses la clave `service_role` en el sitio.
5. Crear al cliente: **Authentication → Users → Add user** (correo + contraseña). Él entra a `panel.html` y completa su perfil; ahí se crea su negocio y su enlace `index.html?n=su-slug`.
6. Publicar: `git push` a `main` con GitHub Pages activo.

### Seguridad

- Cada negocio solo lee y escribe lo suyo (Row Level Security en tablas y en el bucket de fotos).
- El público solo lee negocios publicados y vehículos no ocultos.
- Las fotos se redimensionan y convierten a WebP en el navegador antes de subir (1200 px y miniatura 480 px). El canvas descarta los metadatos EXIF, incluido el GPS.
- Límite de 5 MB por archivo en el bucket.

## Notas

- Un vehículo vendido sigue visible como “Vendido”; oculto desaparece del catálogo.
- Si cada cliente va a tener dominio propio, se publica una copia del sitio con su `CNAME` y su `slug` en `config.js`.

## Prueba gratis, vigencia y avisos (SQL Editor de Supabase)
Cada negocio nuevo recibe 30 días de prueba (`plan = 'prueba'`). Al vencer hay 3 días de gracia; después la página pública se pausa y la agenda deja de aceptar reservas. El panel del dueño sigue abierto y sus datos se conservan. Una prueba por usuario y producto: borrar y recrear la cuenta no la reinicia.

1. Ejecuta `vigencia.sql` (después de `supabase/schema.sql`). Es idempotente.
2. Ejecuta `avisos.sql` para programar los correos diarios (9:00 am Colombia): a 7 días, a 2 días, el día del vencimiento y al pausarse.
3. Crea una cuenta en Resend, genera una API key y guárdala **tú mismo** en el SQL Editor (nunca en el chat ni en el sitio):
   `select vault.create_secret('re_xxx', 'resend_key');`
4. Verifica el dominio remitente en Resend (registros DNS) y ajusta `saas_ajustes` (`remitente`, `copia`, `contacto_wa`, `precio`).

Operación (solo desde el SQL Editor; el público no tiene acceso a estas funciones):
- Activar o renovar tras un pago: `select public.saas_activar('catalogo', 'slug-del-negocio', 30);`.
- Resumen de clientes y días restantes: `select * from public.saas_resumen();`

Pendiente: cobro automático (webhook de Wompi/Mercado Pago que llame a `saas_activar`) y aviso por WhatsApp automático (requiere la API de Meta).


## Planes, asesores y ventas

Cada negocio tiene un plan (`nivel`): **esencial**, **negocio** o **pro**. Durante la prueba gratis (`plan='prueba'`) se ve como Pro.

| | Esencial | Negocio | Pro |
|---|---|---|---|
| Vehículos | 50 | 300 | sin límite |
| Asesores listados (con su WhatsApp) | 3 | 5 | 15 |
| Cuenta propia por asesor | — | ✓ | ✓ |
| Ventas del negocio y por asesor | — | ✓ | ✓ |
| Comisión por asesor y CSV | — | — | ✓ |

Los límites los hacen cumplir triggers en la base de datos (`supabase/planes.sql`), no solo el panel. El dueño no puede subirse de plan solo: el cambio se hace desde el SQL editor.

Orden de ejecución en Supabase: `schema.sql` → `vigencia.sql` → `agenda-saas/planes.sql` → **`supabase/planes.sql`** (este último vuelve a definir `saas_activar`/`saas_resumen` para ambos productos; si vuelves a correr el de la agenda, corre este otra vez después).

```sql
select public.saas_nivel('catalogo','slug-del-cliente','negocio');        -- cambiar plan
select public.saas_activar('catalogo','slug-del-cliente',30,'negocio');    -- activar pago por 30 días con plan
select * from public.saas_resumen();                                       -- ver clientes, plan y vigencia
```

Las ventas son estimadas: usan el precio publicado de cada vehículo marcado como vendido y la fecha en que se marcó (`vendido_en`).
