-- ============================================================================
--  AVISOS POR CORREO (fase 2) — se ejecuta después de vigencia.sql
--  Cada día a las 9:00 am (Colombia) revisa los vencimientos y envía por Resend:
--    · 7 días antes   · 2 días antes   · el día que vence   · 3 días después (página en pausa)
--  Cada aviso sale una sola vez por ciclo. Al renovar (saas_activar) el ciclo cambia y se reinicia.
--  No envía nada hasta que guardes tu clave de Resend (ver README / paso a paso).
--  v2: remitente no-responder@devans.online, plantilla de marca y botón "Pagar mi plan" que abre el panel
--      (pago con Wompi). WhatsApp queda como opción secundaria. Prueba: select public.saas_aviso_prueba('tu@correo.com');
--  Para guardar la clave (la escribes TÚ en el SQL Editor, nunca en el chat):
--      select vault.create_secret('re_xxxxxxxx', 'resend_key');
-- ============================================================================

create extension if not exists pg_net;
create extension if not exists pg_cron;

create table if not exists public.saas_avisos (
  user_id uuid not null, producto text not null, tipo text not null, ciclo date not null,
  enviado timestamptz not null default now(),
  primary key (user_id, producto, tipo, ciclo));
alter table public.saas_avisos enable row level security;

create or replace function public.saas_html(p_txt text) returns text
language sql immutable as $$ select replace(replace(replace(coalesce(p_txt, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;') $$;

-- Plantilla del aviso (misma marca que los correos de acceso)
create or replace function public.saas_aviso_html(p_asunto text, p_msg text, p_panel text, p_wa text, p_precio text) returns text
language sql immutable as $$
  select '<div style="background:#f4f4f5;padding:32px 16px;font-family:Arial,Helvetica,sans-serif;color:#18181b">'
    || '<div style="max-width:520px;margin:0 auto;background:#ffffff;border-radius:12px;padding:32px">'
    || '<p style="margin:0 0 24px;font-size:20px;font-weight:bold;color:#c0262d">Devans</p>'
    || '<h2 style="margin:0 0 16px;font-size:22px">' || public.saas_html(p_asunto) || '</h2>'
    || '<p style="margin:0 0 20px;font-size:15px;line-height:1.6">' || p_msg || '</p>'
    || case when coalesce(p_precio, '') <> '' then '<p style="margin:0 0 20px;font-size:15px">Planes desde <b>' || public.saas_html(p_precio) || '</b> al mes.</p>' else '' end
    || '<p style="margin:0 0 12px"><a href="' || p_panel || '" style="display:inline-block;background:#c0262d;color:#ffffff;text-decoration:none;padding:12px 24px;border-radius:8px;font-weight:bold;font-size:15px">Pagar mi plan</a></p>'
    || '<p style="margin:0 0 24px;font-size:13px;color:#52525b;line-height:1.5">Entra a tu panel, ve a <b>Tu plan</b> y paga con tarjeta, PSE, Nequi o Bancolombia. El plan se renueva solo cuando el pago se aprueba.</p>'
    || '<p style="margin:0;font-size:13px;color:#71717a">¿Dudas? <a href="' || p_wa || '" style="color:#c0262d">Escríbenos por WhatsApp</a>.</p>'
    || '</div><p style="max-width:520px;margin:16px auto 0;font-size:12px;color:#a1a1aa;text-align:center">Enviado por Devans · devans.online</p></div>'
$$;

create or replace function public.saas_enviar_avisos() returns int
language plpgsql security definer set search_path = public, extensions, vault as $$
declare
  k text; rem text; cop text; wa text; precio text;
  r record; d int; t text; asunto text; msg text; cuerpo text; enlace text; panel text; n int := 0; filas int; para text;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_key' limit 1;
  if k is null or k = '' then return 0; end if;
  select valor into rem from saas_ajustes where clave = 'remitente';
  select valor into cop from saas_ajustes where clave = 'copia';
  select valor into wa from saas_ajustes where clave = 'contacto_wa';
  select valor into precio from saas_ajustes where clave = 'precio';

  for r in
    select n1.user_id, 'catálogo de vehículos'::text as prod, 'catalogo'::text as p, n1.nombre, n1.activo_hasta, n1.plan from negocios n1
    union all
    select n2.user_id, 'agenda de citas', 'agenda', n2.nombre, n2.activo_hasta, n2.plan from ag_negocios n2
  loop
    continue when r.plan = 'pausado';
    d := ceil(extract(epoch from (r.activo_hasta - now())) / 86400)::int;
    t := case d when 7 then 'd7' when 2 then 'd2' when 0 then 'd0' when -3 then 'pausa' else null end;
    continue when t is null;

    select u.email into para from auth.users u where u.id = r.user_id;
    continue when para is null;
    insert into saas_avisos (user_id, producto, tipo, ciclo) values (r.user_id, r.p, t, r.activo_hasta::date) on conflict do nothing;
    get diagnostics filas = row_count;
    continue when filas = 0;

    panel := case r.p when 'agenda' then 'https://3v4n5.github.io/agenda-saas/panel.html' else 'https://3v4n5.github.io/catalogo-saas/panel.html' end;
    enlace := 'https://wa.me/' || coalesce(nullif(wa, ''), '573127921501') || '?text=' ||
              replace('Hola, tengo una duda con mi ' || r.prod || ' (' || coalesce(r.nombre, '') || ')', ' ', '%20');
    if t = 'd7' then
      asunto := 'Tu ' || r.prod || ' vence en 7 días';
      msg := 'Tu ' || r.prod || ' <b>' || saas_html(r.nombre) || '</b> vence el ' || to_char(r.activo_hasta at time zone 'America/Bogota', 'DD/MM/YYYY') || '. Para que siga funcionando sin interrupciones, paga tu plan desde el panel.';
    elsif t = 'd2' then
      asunto := 'Quedan 2 días de tu ' || r.prod;
      msg := 'En 2 días vence tu ' || r.prod || ' <b>' || saas_html(r.nombre) || '</b>. Al vencer, tu página pública se pausa y tus clientes dejan de verla. Paga hoy y no se interrumpe.';
    elsif t = 'd0' then
      asunto := 'Tu ' || r.prod || ' venció hoy';
      msg := 'Tu ' || r.prod || ' <b>' || saas_html(r.nombre) || '</b> venció. Tienes 3 días de gracia: pasado ese plazo la página pública se pausa. Tu información está segura y vuelve a aparecer apenas pagues.';
    else
      asunto := 'Tu ' || r.prod || ' está en pausa';
      msg := 'Tu página <b>' || saas_html(r.nombre) || '</b> está en pausa por vencimiento. No perdiste nada: tus datos están guardados y todo se reactiva apenas pagues tu plan.';
    end if;
    cuerpo := saas_aviso_html(asunto, msg, panel, enlace, precio);

    perform net.http_post(
      url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', coalesce(nullif(rem, ''), 'Devans <no-responder@devans.online>'), 'to', jsonb_build_array(para), 'subject', asunto, 'html', cuerpo)
              || case when coalesce(cop, '') <> '' then jsonb_build_object('bcc', jsonb_build_array(cop)) else '{}'::jsonb end);
    n := n + 1;
  end loop;
  return n;
end $$;

-- Envía un aviso de ejemplo a un correo (solo para probar la plantilla y la clave)
create or replace function public.saas_aviso_prueba(p_para text) returns text
language plpgsql security definer set search_path = public, extensions, vault as $$
declare k text; rem text; wa text; precio text; req bigint;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_key' limit 1;
  if k is null or k = '' then return 'falta la clave resend_key en el Vault'; end if;
  select valor into rem from saas_ajustes where clave = 'remitente';
  select valor into wa from saas_ajustes where clave = 'contacto_wa';
  select valor into precio from saas_ajustes where clave = 'precio';
  select net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', coalesce(nullif(rem, ''), 'Devans <no-responder@devans.online>'), 'to', jsonb_build_array(p_para),
      'subject', 'Tu catálogo de vehículos vence en 7 días (prueba)',
      'html', saas_aviso_html('Tu catálogo de vehículos vence en 7 días', 'Este es un <b>correo de prueba</b> del aviso de vencimiento. Así lo recibirán tus clientes 7 días antes de que venza su plan.',
              'https://3v4n5.github.io/catalogo-saas/panel.html', 'https://wa.me/' || coalesce(nullif(wa, ''), '573127921501'), precio))) into req;
  return 'enviado (solicitud ' || req || ')';
end $$;
revoke all on function public.saas_aviso_prueba(text) from public, anon, authenticated;

insert into public.saas_ajustes (clave, valor) values ('remitente', 'Devans <no-responder@devans.online>')
  on conflict (clave) do update set valor = excluded.valor;

revoke all on function public.saas_enviar_avisos() from public, anon, authenticated;

-- Todos los días a las 14:00 UTC = 9:00 am en Colombia
select cron.schedule('saas-avisos', '0 14 * * *', $$select public.saas_enviar_avisos()$$);  -- (si ya existe, se actualiza)
