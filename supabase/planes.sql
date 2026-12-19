-- ============================================================================
--  PLANES, ASESORES Y VENTAS DEL CATÁLOGO — se ejecuta una vez en el SQL Editor (después de
--  schema.sql, vigencia.sql y, de la agenda, planes.sql). Es idempotente: puedes volver a correrla.
--
--    · Esencial: hasta 50 vehículos, hasta 3 asesores visibles en el catálogo (sin cuenta propia).
--      Negocio:  hasta 300 vehículos, hasta 5 asesores con cuenta propia + ventas por asesor (cada asesor ve las suyas).
--      Pro:      vehículos sin límite, hasta 15 asesores + comisión por asesor + exportar a Excel (CSV).
--    · Durante la PRUEBA vigente el negocio tiene todo (como Pro).
--    · El dueño NO puede cambiar su nivel: solo tú, desde aquí:
--        select public.saas_nivel('catalogo', 'lina-escobar', 'negocio');
--        select public.saas_activar('catalogo', 'lina-escobar', 30, 'negocio');   -- activa 30 días y fija el nivel
--    · Esta archivo vuelve a definir saas_nivel / saas_activar / saas_resumen para que sirvan a catálogo Y agenda.
--      Si más adelante vuelves a correr el planes.sql de la agenda, corre este archivo otra vez después.
-- ============================================================================

alter table public.negocios add column if not exists nivel text not null default 'esencial';
alter table public.negocios drop constraint if exists negocios_nivel_chk;
alter table public.negocios add constraint negocios_nivel_chk check (nivel in ('esencial','negocio','pro'));
-- Lina ya tiene ~150 vehículos cargados: Negocio (hasta 300) le conserva todo cuando termine su prueba
update public.negocios set nivel = 'negocio' where slug = 'lina-escobar' and nivel = 'esencial';

-- Nivel efectivo: en prueba vigente = Pro
create or replace function public.cat_nivel_de(neg uuid) returns text
language sql stable security definer set search_path = public as $$
  select case when n.plan = 'prueba' and n.activo_hasta > now() then 'pro' else n.nivel end from negocios n where n.id = neg
$$;
revoke all on function public.cat_nivel_de(uuid) from public, anon;
grant execute on function public.cat_nivel_de(uuid) to authenticated;

-- El dueño no puede subirse de nivel
create or replace function public.cat_nivel_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(auth.role(), '') in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then new.nivel := 'esencial'; else new.nivel := old.nivel; end if;
  end if;
  return new;
end $$;
revoke all on function public.cat_nivel_guard() from public, anon, authenticated;
drop trigger if exists cat_guard_nivel on public.negocios;
create trigger cat_guard_nivel before insert or update on public.negocios for each row execute function public.cat_nivel_guard();

-- ── Asesores (los que atienden: se ven en el catálogo con su propio WhatsApp) ──
create table if not exists public.cat_asesores (
  id uuid primary key default gen_random_uuid(),
  negocio_id uuid not null references public.negocios(id) on delete cascade,
  nombre text not null check (char_length(btrim(nombre)) between 2 and 80),
  cargo text not null default '' check (char_length(cargo) <= 80),
  whatsapp text not null default '' check (whatsapp ~ '^[0-9]{0,15}$'),
  activo boolean not null default true,
  orden int not null default 0,
  creado timestamptz not null default now()
);
create index if not exists cat_asesores_neg on public.cat_asesores(negocio_id, orden);
alter table public.cat_asesores enable row level security;

drop policy if exists "cat_ase_pub" on public.cat_asesores;
create policy "cat_ase_pub" on public.cat_asesores for select using (
  activo and exists (select 1 from public.negocios n where n.id = negocio_id and n.publicado and public.saas_vigente(n.activo_hasta)));
drop policy if exists "cat_ase_dueno" on public.cat_asesores;
create policy "cat_ase_dueno" on public.cat_asesores for all to authenticated
  using (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid()))
  with check (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid()));
grant select on public.cat_asesores to anon;
grant select, insert, update, delete on public.cat_asesores to authenticated;

-- Límite de asesores según el nivel (con el mensaje listo para mostrar)
create or replace function public.cat_ase_limite() returns trigger language plpgsql security definer set search_path = public as $$
declare lim int;
begin
  lim := case public.cat_nivel_de(new.negocio_id) when 'esencial' then 3 when 'negocio' then 5 else 15 end;
  if (select count(*) from cat_asesores where negocio_id = new.negocio_id) >= lim then
    raise exception 'Tu plan permite hasta % asesor(es). Sube de plan para agregar más.', lim;
  end if;
  return new;
end $$;
drop trigger if exists cat_ase_limite on public.cat_asesores;
create trigger cat_ase_limite before insert on public.cat_asesores for each row execute function public.cat_ase_limite();

-- ── Vehículos: asesor asignado, fecha de venta y límite por plan ──
alter table public.vehiculos add column if not exists asesor_id uuid references public.cat_asesores(id) on delete set null;
alter table public.vehiculos add column if not exists vendido_en timestamptz;
create index if not exists vehiculos_asesor on public.vehiculos(asesor_id);

create or replace function public.cat_veh_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare lim int;
begin
  if new.asesor_id is not null and (select negocio_id from cat_asesores where id = new.asesor_id) is distinct from new.negocio_id then
    raise exception 'Ese asesor no pertenece a tu negocio.';
  end if;
  if tg_op = 'INSERT' then
    lim := case public.cat_nivel_de(new.negocio_id) when 'esencial' then 50 when 'negocio' then 300 else null end;
    if lim is not null and (select count(*) from vehiculos where negocio_id = new.negocio_id) >= lim then
      raise exception 'Tu plan permite hasta % vehículos. Sube de plan para agregar más.', lim;
    end if;
    if new.vendido then new.vendido_en := coalesce(new.vendido_en, now()); end if;
  else
    if new.vendido and not old.vendido then new.vendido_en := now();
    elsif not new.vendido then new.vendido_en := null;
    else new.vendido_en := old.vendido_en; end if;
  end if;
  return new;
end $$;
drop trigger if exists cat_veh_guard on public.vehiculos;
create trigger cat_veh_guard before insert or update on public.vehiculos for each row execute function public.cat_veh_guard();

-- ── Comisión por asesor (solo Pro). Tabla aparte: no queda a la vista del público ──
create table if not exists public.cat_comisiones (
  asesor_id uuid primary key references public.cat_asesores(id) on delete cascade,
  negocio_id uuid not null references public.negocios(id) on delete cascade,
  pct numeric(5,2) not null default 0 check (pct between 0 and 100)
);
alter table public.cat_comisiones enable row level security;
revoke all on public.cat_comisiones from anon, public;
drop policy if exists "cat_com_dueno" on public.cat_comisiones;
create policy "cat_com_dueno" on public.cat_comisiones for all to authenticated
  using (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid()))
  with check (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid())
              and negocio_id = (select a.negocio_id from public.cat_asesores a where a.id = asesor_id));
grant select, insert, update, delete on public.cat_comisiones to authenticated;

-- ── Cuentas de equipo: cada asesor entra con su correo y ve SOLO sus vehículos (desde Negocio) ──
create table if not exists public.cat_equipo (
  id uuid primary key default gen_random_uuid(),
  negocio_id uuid not null references public.negocios(id) on delete cascade,
  asesor_id uuid not null unique references public.cat_asesores(id) on delete cascade,
  email text not null check (email = lower(btrim(email)) and email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'),
  creado timestamptz not null default now()
);
create unique index if not exists cat_equipo_email on public.cat_equipo(email);
alter table public.cat_equipo enable row level security;

create or replace function public.cat_mis_asesores() returns setof uuid
language sql stable security definer set search_path = public as $$
  select e.asesor_id from cat_equipo e
  where e.email = lower(auth.email())
    and exists (select 1 from auth.users u where u.id = auth.uid() and u.email_confirmed_at is not null)
    and public.cat_nivel_de(e.negocio_id) in ('negocio', 'pro')
$$;
create or replace function public.cat_mis_negocios() returns setof uuid
language sql stable security definer set search_path = public as $$
  select distinct e.negocio_id from cat_equipo e where e.asesor_id in (select public.cat_mis_asesores())
$$;
create or replace function public.cat_negocio_de(p uuid) returns uuid
language sql stable security definer set search_path = public as $$ select negocio_id from cat_asesores where id = p $$;

create or replace function public.cat_mi_rol() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare n uuid; a record; pl text; hasta timestamptz;
begin
  select id, plan, activo_hasta into n, pl, hasta from negocios where user_id = auth.uid();
  if n is not null then
    return jsonb_build_object('rol','dueno','negocio_id',n,'nivel',public.cat_nivel_de(n),'nivel_base',(select nivel from negocios where id = n),'plan',pl,'activo_hasta',hasta);
  end if;
  select x.id, x.nombre, x.negocio_id into a from cat_asesores x where x.id in (select public.cat_mis_asesores()) order by x.orden limit 1;
  if a.id is not null then
    return jsonb_build_object('rol','staff','negocio_id',a.negocio_id,'asesor_id',a.id,'asesor_nombre',a.nombre,'nivel',public.cat_nivel_de(a.negocio_id));
  end if;
  if exists (select 1 from cat_equipo e where e.email = lower(auth.email())) then return jsonb_build_object('rol', null, 'sin_acceso', true); end if;
  return jsonb_build_object('rol', null);
end $$;
revoke all on function public.cat_mis_asesores(), public.cat_mis_negocios(), public.cat_negocio_de(uuid), public.cat_mi_rol() from public, anon;
grant execute on function public.cat_mis_asesores(), public.cat_mis_negocios(), public.cat_negocio_de(uuid), public.cat_mi_rol() to authenticated;

drop policy if exists "cat_eq_dueno" on public.cat_equipo;
create policy "cat_eq_dueno" on public.cat_equipo for all to authenticated
  using (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid()))
  with check (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid())
              and negocio_id = public.cat_negocio_de(asesor_id)
              and public.cat_nivel_de(negocio_id) in ('negocio', 'pro'));
grant select, insert, update, delete on public.cat_equipo to authenticated;

-- Asesor con cuenta: lee el contexto mínimo y gestiona SOLO sus vehículos
drop policy if exists "cat_neg_staff" on public.negocios;
create policy "cat_neg_staff" on public.negocios for select to authenticated using (id in (select public.cat_mis_negocios()));
drop policy if exists "cat_ase_staff" on public.cat_asesores;
create policy "cat_ase_staff" on public.cat_asesores for select to authenticated using (id in (select public.cat_mis_asesores()));
drop policy if exists "cat_veh_staff_sel" on public.vehiculos;
create policy "cat_veh_staff_sel" on public.vehiculos for select to authenticated using (asesor_id in (select public.cat_mis_asesores()));
drop policy if exists "cat_veh_staff_ins" on public.vehiculos;
create policy "cat_veh_staff_ins" on public.vehiculos for insert to authenticated
  with check (asesor_id in (select public.cat_mis_asesores()) and negocio_id = public.cat_negocio_de(asesor_id));
drop policy if exists "cat_veh_staff_upd" on public.vehiculos;
create policy "cat_veh_staff_upd" on public.vehiculos for update to authenticated
  using (asesor_id in (select public.cat_mis_asesores()))
  with check (asesor_id in (select public.cat_mis_asesores()) and negocio_id = public.cat_negocio_de(asesor_id));
drop policy if exists "cat_veh_staff_del" on public.vehiculos;
create policy "cat_veh_staff_del" on public.vehiculos for delete to authenticated using (asesor_id in (select public.cat_mis_asesores()));

-- Fotos: el asesor también puede subir/quitar fotos en la carpeta de su negocio
drop policy if exists "fotos_subir_equipo" on storage.objects;
create policy "fotos_subir_equipo" on storage.objects for insert to authenticated with check (
  bucket_id = 'fotos' and (storage.foldername(name))[1] in (select id::text from public.negocios where id in (select public.cat_mis_negocios())));
drop policy if exists "fotos_borrar_equipo" on storage.objects;
create policy "fotos_borrar_equipo" on storage.objects for delete to authenticated using (
  bucket_id = 'fotos' and (storage.foldername(name))[1] in (select id::text from public.negocios where id in (select public.cat_mis_negocios())));

-- ── Ventas y comisiones ─────────────────────────────────────────────────────
-- Cuenta como VENTA un vehículo marcado «vendido» (por su precio publicado) en la fecha en que se marcó.
-- Los vendidos antes de existir esta función no tienen fecha: entran en «vendidos en total», no en el periodo.
-- Dueño: todo. Asesor: solo lo suyo. Valores ESTIMADOS (precio de lista, no el de cierre).
create or replace function public.cat_resumen(p_desde date, p_hasta date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare n negocios; es_staff boolean := false; mi uuid; nv text; pro boolean; tz constant text := 'America/Bogota';
begin
  select * into n from negocios where user_id = auth.uid();
  if n.id is null then
    select x.id into mi from cat_asesores x where x.id in (select public.cat_mis_asesores()) order by x.orden limit 1;
    if mi is null then raise exception 'Sin acceso.'; end if;
    select * into n from negocios where id = (select negocio_id from cat_asesores where id = mi);
    es_staff := true;
  end if;
  nv := public.cat_nivel_de(n.id); pro := nv = 'pro';
  if nv = 'esencial' then raise exception 'Las ventas por asesor están disponibles desde el plan Negocio.'; end if;
  if p_hasta < p_desde or p_hasta - p_desde > 400 then raise exception 'Rango de fechas no válido.'; end if;
  return (
    with v as (
      select ve.asesor_id, ve.vendido, ve.oculto, coalesce(ve.precio, 0) as precio, ve.vendido_en,
             (ve.vendido_en at time zone tz)::date as dia
      from vehiculos ve where ve.negocio_id = n.id and (not es_staff or ve.asesor_id = mi)
    ), aa as (
      select x.id, x.nombre, case when pro then coalesce((select k.pct from cat_comisiones k where k.asesor_id = x.id), 0) else 0 end as pct
      from cat_asesores x where x.negocio_id = n.id and (not es_staff or x.id = mi)
      union all
      select null::uuid, 'Sin asesor asignado', 0 where not es_staff
    ), por_ase as (
      select aa.id as asesor_id, aa.nombre, aa.pct as comision_pct,
        count(*) filter (where not v.vendido and not v.oculto)::int as disponibles,
        coalesce(sum(v.precio) filter (where not v.vendido and not v.oculto), 0)::bigint as valor_disponible,
        count(*) filter (where v.vendido)::int as vendidos_total,
        count(*) filter (where v.vendido and v.dia between p_desde and p_hasta)::int as vendidos,
        coalesce(sum(v.precio) filter (where v.vendido and v.dia between p_desde and p_hasta), 0)::bigint as valor_vendido
      from aa left join v on v.asesor_id is not distinct from aa.id
      group by aa.id, aa.nombre, aa.pct
    ), por_dia as (
      select dia, sum(precio)::bigint as valor, count(*)::int as vendidos from v where vendido and dia between p_desde and p_hasta group by dia
    )
    select jsonb_build_object(
      'nivel', nv, 'estimado', true,
      'total', jsonb_build_object(
        'disponibles', coalesce((select sum(disponibles) from por_ase), 0),
        'valor_disponible', coalesce((select sum(valor_disponible) from por_ase), 0),
        'vendidos', coalesce((select sum(vendidos) from por_ase), 0),
        'valor_vendido', coalesce((select sum(valor_vendido) from por_ase), 0),
        'vendidos_total', coalesce((select sum(vendidos_total) from por_ase), 0),
        'comision', case when pro then coalesce((select sum(round(valor_vendido * comision_pct / 100.0)) from por_ase), 0) else 0 end),
      'por_asesor', coalesce((select jsonb_agg(jsonb_build_object('asesor_id', asesor_id, 'nombre', nombre, 'disponibles', disponibles,
          'valor_disponible', valor_disponible, 'vendidos', vendidos, 'valor_vendido', valor_vendido, 'vendidos_total', vendidos_total,
          'comision_pct', comision_pct, 'comision', case when pro then round(valor_vendido * comision_pct / 100.0) else 0 end)
          order by valor_vendido desc, nombre) from por_ase where asesor_id is not null or not es_staff), '[]'::jsonb),
      'por_dia', coalesce((select jsonb_agg(jsonb_build_object('dia', dia, 'valor', valor, 'vendidos', vendidos) order by dia) from por_dia), '[]'::jsonb)
    )
  );
end $$;
revoke all on function public.cat_resumen(date, date) from public, anon;
grant execute on function public.cat_resumen(date, date) to authenticated;

-- ── Para ti (SQL Editor): sirven a catálogo y agenda ───────────────────────
create or replace function public.saas_nivel(p_producto text, p_slug text, p_nivel text) returns text
language plpgsql security definer set search_path = public as $$
begin
  if p_nivel not in ('esencial','negocio','pro') then raise exception 'nivel: esencial, negocio o pro'; end if;
  if p_producto = 'catalogo' then update negocios set nivel = p_nivel where slug = p_slug;
  elsif p_producto = 'agenda' then update ag_negocios set nivel = p_nivel where slug = p_slug;
  else raise exception 'producto debe ser catalogo o agenda'; end if;
  if not found then raise exception 'No existe ese negocio (%).', p_slug; end if;
  return p_nivel;
end $$;
revoke all on function public.saas_nivel(text, text, text) from public, anon, authenticated;

drop function if exists public.saas_activar(text, text, int, text);
create or replace function public.saas_activar(p_producto text, p_slug text, p_dias int default 30, p_nivel text default null)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare nueva timestamptz;
begin
  if p_nivel is not null and p_nivel not in ('esencial','negocio','pro') then raise exception 'nivel: esencial, negocio o pro'; end if;
  if p_producto = 'catalogo' then
    update negocios set plan = 'activo', activo_hasta = greatest(now(), activo_hasta) + make_interval(days => p_dias),
      nivel = coalesce(p_nivel, nivel) where slug = p_slug returning activo_hasta into nueva;
  elsif p_producto = 'agenda' then
    update ag_negocios set plan = 'activo', activo_hasta = greatest(now(), activo_hasta) + make_interval(days => p_dias),
      nivel = coalesce(p_nivel, nivel) where slug = p_slug returning activo_hasta into nueva;
  else raise exception 'producto debe ser catalogo o agenda'; end if;
  if nueva is null then raise exception 'No existe ese negocio (%).', p_slug; end if;
  return nueva;
end $$;
revoke all on function public.saas_activar(text, text, int, text) from public, anon, authenticated;

drop function if exists public.saas_resumen();
create or replace function public.saas_resumen()
returns table (producto text, slug text, nombre text, plan text, nivel text, activo_hasta timestamptz, dias_restantes int, correo text)
language sql security definer set search_path = public as $$
  select 'catalogo', n.slug, n.nombre, n.plan, n.nivel, n.activo_hasta, ceil(extract(epoch from n.activo_hasta - now()) / 86400)::int, u.email::text
    from negocios n left join auth.users u on u.id = n.user_id
  union all
  select 'agenda', n.slug, n.nombre, n.plan, n.nivel, n.activo_hasta, ceil(extract(epoch from n.activo_hasta - now()) / 86400)::int, u.email::text
    from ag_negocios n left join auth.users u on u.id = n.user_id
  order by 6
$$;
revoke all on function public.saas_resumen() from public, anon, authenticated;
