-- ============================================================================
--  PORTAL «MI CUENTA» (devans.online/cuenta.html)
--  · saas_mis_servicios(): todo lo que la persona con sesión tiene contratado en
--    catálogo, agenda, menú y talleres (como dueña o como parte del equipo) y sus pagos.
--  · saas_admin_clientes(): solo para super admins (saas_admins): todos los
--    negocios de las cuatro apps con correo del dueño, plan y vencimiento.
--  Requiere admin.sql (saas_admins, saas_es_admin).
-- ============================================================================

create or replace function public.saas_mis_servicios() returns jsonb
language sql stable security definer set search_path = public as $$
  with u as (select auth.uid() as id, (select lower(email) from auth.users where id = auth.uid()) as email,
                    (select nullif(btrim(raw_user_meta_data->>'nombre'), '') from auth.users where id = auth.uid()) as persona,
                    (select nullif(btrim(raw_user_meta_data->>'telefono'), '') from auth.users where id = auth.uid()) as telefono),
  s as (
    select 'catalogo' as producto, 'dueno' as rol, n.nombre, n.slug, n.plan, n.nivel, cat_nivel_de(n.id) as efectivo, n.activo_hasta, n.publicado,
           (select v.fotos->0->>'t' from vehiculos v where v.negocio_id = n.id and not v.oculto and not v.vendido and jsonb_array_length(v.fotos) > 0 order by (v.ref = n.destacado) desc, v.orden limit 1) as imagen
      from negocios n, u where n.user_id = u.id
    union all
    select 'catalogo', 'equipo', n.nombre, n.slug, n.plan, n.nivel, cat_nivel_de(n.id), n.activo_hasta, n.publicado,
           (select v.fotos->0->>'t' from vehiculos v where v.negocio_id = n.id and not v.oculto and not v.vendido and jsonb_array_length(v.fotos) > 0 order by (v.ref = n.destacado) desc, v.orden limit 1)
      from cat_equipo e join negocios n on n.id = e.negocio_id, u where e.email = u.email and n.user_id <> u.id
    union all
    select 'agenda', 'dueno', n.nombre, n.slug, n.plan, n.nivel, ag_nivel_de(n.id), n.activo_hasta, n.publicado, null::text
      from ag_negocios n, u where n.user_id = u.id
    union all
    select 'agenda', 'equipo', n.nombre, n.slug, n.plan, n.nivel, ag_nivel_de(n.id), n.activo_hasta, n.publicado, null::text
      from ag_equipo e join ag_negocios n on n.id = e.negocio_id, u where e.email = u.email and n.user_id <> u.id
    union all
    select 'menu', 'dueno', n.nombre, n.slug, n.plan, n.nivel, mn_nivel_de(n.id), n.activo_hasta, n.publicado, nullif(n.portada_url, '')
      from mn_negocios n, u where n.user_id = u.id
    union all
    select 'talleres', 'dueno', n.nombre, n.slug, n.plan, n.nivel, tl_nivel_de(n.id), n.activo_hasta, n.publicado, nullif(n.portada_url, '')
      from tl_negocios n, u where n.user_id = u.id
  )
  select jsonb_build_object(
    'email', (select email from u),
    'nombre', (select persona from u),
    'telefono', (select telefono from u),
    'admin', saas_es_admin(),
    'servicios', coalesce((select jsonb_agg(jsonb_build_object(
        'producto', producto, 'rol', rol, 'nombre', nombre, 'slug', slug, 'plan', plan,
        'nivel', nivel, 'efectivo', efectivo, 'activo_hasta', activo_hasta,
        'vigente', activo_hasta > now(), 'publicado', publicado, 'imagen', imagen)
        order by array_position(array['catalogo','agenda','menu','talleres'], producto), rol) from s), '[]'::jsonb),
    'pagos', coalesce((select jsonb_agg(jsonb_build_object(
        'fecha', p.creado, 'producto', p.producto, 'nivel', p.nivel, 'periodo', p.periodo,
        'monto', p.monto_centavos / 100, 'estado', p.estado, 'activo_hasta', p.activo_hasta) order by p.creado desc)
      from (select * from saas_pagos p
            where exists (select 1 from s where s.rol = 'dueno' and s.producto = p.producto and s.slug = p.slug)
            order by p.creado desc limit 20) p), '[]'::jsonb)
  )
$$;
revoke all on function public.saas_mis_servicios() from public, anon;
grant execute on function public.saas_mis_servicios() to authenticated;

create or replace function public.saas_admin_clientes() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not saas_es_admin() then raise exception 'Solo para administradores de Devans.'; end if;
  return coalesce((select jsonb_agg(x order by x->>'creado' desc) from (
    select jsonb_build_object('producto', 'catalogo', 'nombre', n.nombre, 'slug', n.slug, 'email', a.email, 'dueno', nullif(btrim(a.raw_user_meta_data->>'nombre'), ''),
           'plan', n.plan, 'nivel', n.nivel, 'activo_hasta', n.activo_hasta, 'creado', n.creado,
           'demo', exists (select 1 from saas_admins s where s.user_id = n.user_id),
           'cantidad', (select count(*) from vehiculos v where v.negocio_id = n.id)) x
      from negocios n left join auth.users a on a.id = n.user_id
    union all
    select jsonb_build_object('producto', 'agenda', 'nombre', n.nombre, 'slug', n.slug, 'email', a.email, 'dueno', nullif(btrim(a.raw_user_meta_data->>'nombre'), ''),
           'plan', n.plan, 'nivel', n.nivel, 'activo_hasta', n.activo_hasta, 'creado', n.creado,
           'demo', exists (select 1 from saas_admins s where s.user_id = n.user_id),
           'cantidad', (select count(*) from ag_citas c where c.negocio_id = n.id and c.inicio > now() - interval '30 days'))
      from ag_negocios n left join auth.users a on a.id = n.user_id
    union all
    select jsonb_build_object('producto', 'menu', 'nombre', n.nombre, 'slug', n.slug, 'email', a.email, 'dueno', nullif(btrim(a.raw_user_meta_data->>'nombre'), ''),
           'plan', n.plan, 'nivel', n.nivel, 'activo_hasta', n.activo_hasta, 'creado', n.creado,
           'demo', exists (select 1 from saas_admins s where s.user_id = n.user_id),
           'cantidad', (select count(*) from mn_platos p where p.negocio_id = n.id))
      from mn_negocios n left join auth.users a on a.id = n.user_id
    union all
    select jsonb_build_object('producto', 'talleres', 'nombre', n.nombre, 'slug', n.slug, 'email', a.email, 'dueno', nullif(btrim(a.raw_user_meta_data->>'nombre'), ''),
           'plan', n.plan, 'nivel', n.nivel, 'activo_hasta', n.activo_hasta, 'creado', n.creado,
           'demo', exists (select 1 from saas_admins s where s.user_id = n.user_id),
           'cantidad', (select count(*) from tl_ordenes o where o.negocio_id = n.id and o.creado > now() - interval '30 days'))
      from tl_negocios n left join auth.users a on a.id = n.user_id
  ) t), '[]'::jsonb);
end $$;
revoke all on function public.saas_admin_clientes() from public, anon;
grant execute on function public.saas_admin_clientes() to authenticated;
