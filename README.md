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
