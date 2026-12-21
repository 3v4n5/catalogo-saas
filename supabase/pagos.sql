-- Pagos con Wompi (catálogo y agenda)
-- Registra cada transacción una sola vez y, si está aprobada y el monto es el correcto,
-- activa o renueva el plan con saas_activar. Solo la llama la función wompi-eventos (service_role).

create table if not exists public.saas_pagos (
  id            text primary key,          -- id de la transacción en Wompi
  referencia    text not null,
  producto      text,
  slug          text,
  nivel         text,
  periodo       text,                      -- 'm' mensual, 'a' anual
  monto_centavos bigint,
  estado        text,                      -- APPROVED, DECLINED, VOIDED, ERROR, PENDING
  aplicado      boolean not null default false,
  activo_hasta  timestamptz,
  nota          text,
  creado        timestamptz not null default now(),
  actualizado   timestamptz not null default now()
);
alter table public.saas_pagos enable row level security;  -- sin políticas: nadie la lee desde el navegador
revoke all on public.saas_pagos from anon, authenticated;

create or replace function public.saas_precio(p_nivel text, p_periodo text) returns bigint
language sql immutable as $$
  select case p_nivel
    when 'esencial' then case p_periodo when 'm' then 4900000  when 'a' then 49000000  end
    when 'negocio'  then case p_periodo when 'm' then 8900000  when 'a' then 89000000  end
    when 'pro'      then case p_periodo when 'm' then 14900000 when 'a' then 149000000 end
  end::bigint
$$;

-- Referencia: producto__slug__nivel__periodo__aleatorio   (ej. catalogo__lina-escobar__negocio__m__a1b2c3d4)
create or replace function public.saas_pago_wompi(p_tx jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_id text := p_tx->>'id';
  v_ref text := p_tx->>'reference';
  v_estado text := p_tx->>'status';
  v_monto bigint := (p_tx->>'amount_in_cents')::bigint;
  v_moneda text := p_tx->>'currency';
  parte text[]; v_prod text; v_slug text; v_nivel text; v_per text;
  v_ya boolean; v_hasta timestamptz;
begin
  if v_id is null or v_ref is null then return 'sin datos'; end if;
  parte := string_to_array(v_ref, '__');
  if array_length(parte, 1) <> 5 then
    insert into saas_pagos (id, referencia, estado, monto_centavos, nota) values (v_id, v_ref, v_estado, v_monto, 'referencia ajena a los planes')
      on conflict (id) do update set estado = excluded.estado, actualizado = now();
    return 'ignorado';
  end if;
  v_prod := parte[1]; v_slug := parte[2]; v_nivel := parte[3]; v_per := parte[4];

  insert into saas_pagos (id, referencia, producto, slug, nivel, periodo, monto_centavos, estado)
    values (v_id, v_ref, v_prod, v_slug, v_nivel, v_per, v_monto, v_estado)
    on conflict (id) do update set estado = excluded.estado, actualizado = now()
    returning aplicado into v_ya;

  if v_estado <> 'APPROVED' then return 'estado ' || v_estado; end if;
  if v_ya then return 'ya aplicado'; end if;
  if v_moneda <> 'COP' or v_monto is distinct from saas_precio(v_nivel, v_per) then
    update saas_pagos set nota = 'monto o moneda no coinciden con el plan' where id = v_id;
    return 'monto incorrecto';
  end if;

  begin
    v_hasta := saas_activar(v_prod, v_slug, case v_per when 'a' then 365 else 30 end, v_nivel);
  exception when others then
    update saas_pagos set nota = left(sqlerrm, 300), actualizado = now() where id = v_id;
    return 'error: ' || sqlerrm;
  end;
  update saas_pagos set aplicado = true, activo_hasta = v_hasta, nota = null, actualizado = now() where id = v_id;
  return 'activado hasta ' || v_hasta;
end $$;
revoke all on function public.saas_pago_wompi(jsonb) from public, anon, authenticated;
grant execute on function public.saas_pago_wompi(jsonb) to service_role;

-- Para ti:  select * from public.saas_pagos order by creado desc;
