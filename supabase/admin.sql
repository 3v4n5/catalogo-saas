-- ============================================================================
--  SUPER ADMIN DE DEVANS + DEMOS PERMANENTES EN LAS CUATRO APPS
--  · saas_admins: usuarios con acceso de administrador (hoy: Evans).
--  · A cada admin se le crea (si no tiene) un negocio de demostración en catálogo,
--    agenda, menú y talleres, en plan Pro y sin vencimiento (hasta 2099), con datos y fotos.
--  · Se puede repetir sin problema: no duplica nada.
-- ============================================================================

-- la agenda guarda foto por servicio (la página de reservas ya la muestra)
alter table public.ag_servicios add column if not exists foto text default '';

create table if not exists public.saas_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  creado timestamptz not null default now()
);
alter table public.saas_admins enable row level security;   -- sin políticas: nadie la lee desde la web
revoke all on public.saas_admins from anon, authenticated;

create or replace function public.saas_es_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from saas_admins where user_id = auth.uid())
$$;
revoke all on function public.saas_es_admin() from public, anon;
grant execute on function public.saas_es_admin() to authenticated;

insert into public.saas_admins (user_id)
select id from auth.users where lower(email) = 'evansmondragon@outlook.com'
on conflict do nothing;

do $$
declare
  u uuid; nid uuid; cid uuid; ases uuid[]; prof uuid[]; srv uuid[]; i int; d date;
  img text := 'https://images.unsplash.com/photo-';
  q text := '?auto=format&fit=crop&q=75&w=';
  hasta timestamptz := '2099-12-31 23:59:00-05';
begin
  for u in select user_id from saas_admins loop

    -- ───────── CATÁLOGO DE VEHÍCULOS ─────────
    if not exists (select 1 from negocios where user_id = u) then
      insert into negocios (user_id, slug, nombre, cargo, ciudad, telefono, whatsapp, horario, direccion, foto_url, color_marca, fuente, publicado)
      values (u, case when exists (select 1 from negocios where slug = 'demo-autos-devans') then 'demo-autos-' || left(u::text, 6) else 'demo-autos-devans' end, 'AutoMax Cali', 'Usados certificados · Demo Devans', 'Cali', '312 792 1501', '573127921501',
              'Lun a sáb · 8 am a 6 pm', 'Av. 6N # 25-40, Cali', '', '#1d4ed8', 'deportiva', true)
      returning id into nid;
      insert into cat_asesores (negocio_id, nombre, cargo, whatsapp, activo, orden) values
        (nid, 'Laura Gómez', 'Asesora comercial', '573127921501', true, 0),
        (nid, 'Andrés Ríos', 'Asesor comercial', '573127921501', true, 1),
        (nid, 'Camila Torres', 'Asesora de financiación', '573127921501', true, 2);
      select array_agg(id order by orden) into ases from cat_asesores where negocio_id = nid;
      insert into cat_comisiones (negocio_id, asesor_id, pct) values (nid, ases[1], 2), (nid, ases[2], 1.5), (nid, ases[3], 1.8)
        on conflict do nothing;
      insert into vehiculos (negocio_id, ref, marca, modelo, tipo, color, anio, km, precio, transmision, combustible, motor, traccion, nota, vendido, oculto, orden, fotos, asesor_id, vendido_en) values
        (nid, 'MZD301', 'Mazda', '3 Grand Touring', 'Sedán', 'Azul', 2022, 31000, 89500000, 'Automática', 'Gasolina', '2.5', '4x2', 'Único dueño, mantenimientos en concesionario.', false, false, 0,
          jsonb_build_array(jsonb_build_object('g', img || '1565043666747-69f6646db940' || q || '1200', 't', img || '1565043666747-69f6646db940' || q || '480')), ases[1], null),
        (nid, 'CX5220', 'Mazda', 'CX-5 Touring', 'SUV', 'Gris', 2021, 45000, 104000000, 'Automática', 'Gasolina', '2.0', '4x2', 'Recibimos tu carro como parte de pago.', false, false, 1,
          jsonb_build_array(jsonb_build_object('g', img || '1565043762739-73ca9d0e0c77' || q || '1200', 't', img || '1565043762739-73ca9d0e0c77' || q || '480'),
                            jsonb_build_object('g', img || '1564151445727-db6888dafc6a' || q || '1200', 't', img || '1564151445727-db6888dafc6a' || q || '480')), ases[2], null),
        (nid, 'BMW330', 'BMW', 'X3 xDrive30i', 'SUV', 'Negro', 2020, 52000, 159000000, 'Automática', 'Gasolina', '2.0 Turbo', 'AWD', 'Full equipo, techo panorámico.', false, false, 2,
          jsonb_build_array(jsonb_build_object('g', img || '1574023240744-64c47c8c0676' || q || '1200', 't', img || '1574023240744-64c47c8c0676' || q || '480')), ases[1], null),
        (nid, 'SUV777', 'Toyota', 'Fortuner SRV', 'SUV', 'Blanco', 2019, 78000, 148000000, 'Automática', 'Diésel', '2.8', '4x4', '7 puestos, peritaje al día.', false, false, 3,
          jsonb_build_array(jsonb_build_object('g', img || '1697652169110-558fd666a520' || q || '1200', 't', img || '1697652169110-558fd666a520' || q || '480')), ases[3], null),
        (nid, 'KIA456', 'Kia', 'Sportage Zenith', 'SUV', 'Gris', 2023, 18000, 118000000, 'Automática', 'Gasolina', '2.0', '4x2', 'Garantía de fábrica vigente.', false, false, 4,
          jsonb_build_array(jsonb_build_object('g', img || '1714703394111-a4ef8bfc750f' || q || '1200', 't', img || '1714703394111-a4ef8bfc750f' || q || '480')), ases[2], null),
        (nid, 'CHV123', 'Chevrolet', 'Onix Turbo', 'Sedán', 'Rojo', 2022, 26000, 63500000, 'Mecánica', 'Gasolina', '1.0 Turbo', '4x2', '', false, false, 5,
          jsonb_build_array(jsonb_build_object('g', img || '1697838081359-8433125b77e9' || q || '1200', 't', img || '1697838081359-8433125b77e9' || q || '480')), ases[3], null),
        (nid, 'RNT890', 'Renault', 'Duster Intens', 'SUV', 'Naranja', 2021, 41000, 72000000, 'Mecánica', 'Gasolina', '1.3 Turbo', '4x2', '', true, false, 6, '[]'::jsonb, ases[1], now() - interval '3 days'),
        (nid, 'NSN321', 'Nissan', 'Kicks Exclusive', 'SUV', 'Blanco', 2022, 22000, 84000000, 'Automática', 'Gasolina', '1.6', '4x2', '', true, false, 7, '[]'::jsonb, ases[2], now() - interval '9 days'),
        (nid, 'HYN654', 'Hyundai', 'Tucson', 'SUV', 'Plata', 2020, 60000, 98000000, 'Automática', 'Gasolina', '2.0', '4x2', '', true, false, 8, '[]'::jsonb, ases[3], now() - interval '17 days');
      update negocios set destacado = 'CX5220' where id = nid;
    end if;
    update negocios set plan = 'activo', nivel = 'pro', activo_hasta = hasta where user_id = u;

    -- ───────── AGENDA DE CITAS ─────────
    if not exists (select 1 from ag_negocios where user_id = u) then
      insert into ag_negocios (user_id, slug, nombre, descripcion, ciudad, direccion, telefono, whatsapp, color_marca, fuente, portada, paso_min, descanso_min, anticipacion_min, dias_max, auto_confirmar, publicado)
      values (u, case when exists (select 1 from ag_negocios where slug = 'demo-barberia-devans') then 'demo-barberia-' || left(u::text, 6) else 'demo-barberia-devans' end, 'Barbería Central', 'Cortes clásicos y modernos · Demo Devans', 'Cali', 'Cra. 100 # 11-60, Cali', '312 792 1501', '573127921501',
              '#0e7c6b', 'moderna', 'https://images.unsplash.com/photo-1792735207211-a96ca7e6ea77?q=80&fm=jpg&fit=crop&auto=format&w=1600&h=700', 30, 0, 60, 30, true, true)
      returning id into nid;
      update ag_profesionales set nombre = 'Juan Pablo', cargo = 'Barbero principal', orden = 0 where negocio_id = nid;
      insert into ag_profesionales (negocio_id, nombre, cargo, orden) values (nid, 'Sebastián', 'Barbero', 1), (nid, 'Valentina', 'Estilista', 2);
      select array_agg(id order by orden) into prof from ag_profesionales where negocio_id = nid;
      insert into ag_servicios (negocio_id, nombre, descripcion, duracion_min, precio, activo, orden) values
        (nid, 'Corte clásico', 'Corte a tijera o máquina, lavado y peinado.', 30, 25000, true, 0),
        (nid, 'Corte + barba', 'Corte completo y perfilado de barba con toalla caliente.', 60, 40000, true, 1),
        (nid, 'Arreglo de barba', 'Perfilado y diseño de barba.', 30, 18000, true, 2),
        (nid, 'Corte infantil', 'Para niños hasta 12 años.', 30, 20000, true, 3);
      select array_agg(id order by orden) into srv from ag_servicios where negocio_id = nid;
      for i in 1..3 loop
        insert into ag_horarios (negocio_id, prof_id, dia, desde, hasta)
        select nid, prof[i], dd, '09:00', '19:00' from generate_series(1, 6) dd;
      end loop;
      insert into ag_comisiones (prof_id, negocio_id, pct) values (prof[1], nid, 40), (prof[2], nid, 35), (prof[3], nid, 35) on conflict do nothing;
      -- citas de ejemplo: completadas en los últimos días y próximas confirmadas
      for i in 1..12 loop
        d := (now() at time zone 'America/Bogota')::date - (i % 6 + 1);
        insert into ag_citas (negocio_id, servicio_id, prof_id, prof_nombre, servicio_nombre, duracion_min, inicio, fin, cliente_nombre, cliente_tel, estado)
        select nid, s.id, prof[1 + i % 3], p.nombre, s.nombre, s.duracion_min,
               ((d + time '09:00' + make_interval(mins => 60 * (i % 8))) at time zone 'America/Bogota'),
               ((d + time '09:00' + make_interval(mins => 60 * (i % 8) + s.duracion_min)) at time zone 'America/Bogota'),
               (array['Carlos M.','Diego R.','Felipe A.','Mateo S.','Andrés P.','Luis G.'])[1 + i % 6], '3001234567', 'completada'
        from ag_servicios s, ag_profesionales p where s.id = srv[1 + i % 4] and p.id = prof[1 + i % 3];
      end loop;
      for i in 1..5 loop
        d := (now() at time zone 'America/Bogota')::date + i;
        if extract(dow from d) = 0 then d := d + 1; end if;
        insert into ag_citas (negocio_id, servicio_id, prof_id, prof_nombre, servicio_nombre, duracion_min, inicio, fin, cliente_nombre, cliente_tel, estado)
        select nid, s.id, prof[1 + i % 3], p.nombre, s.nombre, s.duracion_min,
               ((d + time '10:00' + make_interval(mins => 90 * (i % 4))) at time zone 'America/Bogota'),
               ((d + time '10:00' + make_interval(mins => 90 * (i % 4) + s.duracion_min)) at time zone 'America/Bogota'),
               (array['Santiago L.','Julián V.','Tomás B.','Nicolás C.','Samuel O.'])[i], '3007654321', 'confirmada'
        from ag_servicios s, ag_profesionales p where s.id = srv[1 + i % 4] and p.id = prof[1 + i % 3];
      end loop;
    end if;
    update ag_negocios set plan = 'activo', nivel = 'pro', activo_hasta = hasta where user_id = u;

    -- ───────── MENÚ DIGITAL ─────────
    if not exists (select 1 from mn_negocios where user_id = u) then
      insert into mn_negocios (user_id, slug, nombre) values (u, case when exists (select 1 from mn_negocios where slug = 'demo-restaurante-devans') then 'demo-restaurante-' || left(u::text, 6) else 'demo-restaurante-devans' end, 'La Fonda · Demo Devans') returning id into nid;
    else
      select id into nid from mn_negocios where user_id = u;
    end if;
    update mn_negocios set slug = case when slug like 'restaurante-prueba-devans%' and not exists (select 1 from mn_negocios x where x.slug = 'demo-restaurante-devans') then 'demo-restaurante-devans' else slug end,
      nombre = case when nombre in ('', 'Restaurante Prueba Devans') then 'La Fonda · Demo Devans' else nombre end,
      descripcion = case when descripcion in ('', 'Restaurante de prueba para el pago en línea') then 'Comida típica vallecaucana. Pide desde tu mesa o para llevar.' else descripcion end,
      portada_url = case when portada_url = '' then img || '1702827495434-629df15aa136' || q || '1400' else portada_url end,
      color_marca = case when color_marca = '' then '#b45309' else color_marca end,
      fuente = 'elegante', ciudad = 'Cali', direccion = coalesce(nullif(direccion, ''), 'San Antonio, Cali'), wifi = coalesce(nullif(wifi, ''), 'LaFonda2026'),
      whatsapp = coalesce(nullif(whatsapp, ''), '573127921501'), horario = coalesce(nullif(horario, ''), 'Lun a dom · 11 am a 9 pm'),
      modo_pedido = 'ticket', acepta_llevar = true, acepta_mesa = true, mesas = greatest(mesas, 10), acepta_domicilio = true,
      costo_domicilio = 5000, pedido_minimo = 20000, ingles = true, prefijo = 'A',
      plan = 'activo', nivel = 'pro', activo_hasta = hasta
    where id = nid;
    if (select count(*) from mn_platos where negocio_id = nid) < 6 then
      delete from mn_platos where negocio_id = nid;
      delete from mn_categorias where negocio_id = nid;
      insert into mn_categorias (negocio_id, nombre, nombre_en, orden) values (nid, 'Platos fuertes', 'Main dishes', 0), (nid, 'Para compartir', 'To share', 1), (nid, 'Bebidas', 'Drinks', 2);
      insert into mn_categorias (negocio_id, nombre, nombre_en, desde, hasta, orden) values (nid, 'Almuerzo del día', 'Today''s lunch', '11:00', '15:30', 3);
      select id into cid from mn_categorias where negocio_id = nid and orden = 0;
      insert into mn_platos (negocio_id, categoria_id, nombre, nombre_en, descripcion, descripcion_en, precio, etiquetas, opciones, foto, orden) values
        (nid, cid, 'Bandeja paisa', 'Bandeja paisa', 'Fríjoles, chicharrón, carne molida, chorizo, huevo, arroz, aguacate y arepa.', 'Beans, pork belly, ground beef, chorizo, egg, rice, avocado and arepa.', 32000, '{popular}',
          '[{"nombre":"Bebida","min":0,"max":1,"items":[{"n":"Limonada natural","p":4000},{"n":"Jugo de lulo","p":5000}]},{"nombre":"Término del huevo","min":1,"max":1,"items":[{"n":"Frito","p":0},{"n":"Pericos","p":0}]}]',
          jsonb_build_object('g', img || '1736451179746-daec547771e5' || q || '1100', 't', img || '1736451179746-daec547771e5' || q || '440'), 0),
        (nid, cid, 'Chile relleno con arroz', 'Stuffed pepper with rice', 'Pimentón relleno de carne, arroz y ensalada.', 'Pepper stuffed with beef, rice and salad.', 28000, '{chef}', '[]',
          jsonb_build_object('g', img || '1628394029760-0d7b0e083f90' || q || '1100', 't', img || '1628394029760-0d7b0e083f90' || q || '440'), 1),
        (nid, cid, 'Plato del día', 'Daily special', 'Pregunta por el plato del día.', 'Ask for today''s special.', 22000, '{nuevo}', '[]',
          jsonb_build_object('g', img || '1727188624239-2d0fd9bef5c1' || q || '1100', 't', img || '1727188624239-2d0fd9bef5c1' || q || '440'), 2);
      select id into cid from mn_categorias where negocio_id = nid and orden = 1;
      insert into mn_platos (negocio_id, categoria_id, nombre, nombre_en, descripcion, descripcion_en, precio, etiquetas, opciones, foto, orden) values
        (nid, cid, 'Tacos de pulpo', 'Octopus tacos', 'Tres tacos con pulpo a la parrilla y salsa de la casa.', 'Three grilled octopus tacos with house salsa.', 26000, '{picante}', '[]',
          jsonb_build_object('g', img || '1582234372722-50d7ccc30ebd' || q || '1100', 't', img || '1582234372722-50d7ccc30ebd' || q || '440'), 3),
        (nid, cid, 'Picada familiar', 'Family platter', 'Carnes, chorizo, papa criolla, maduro y arepa.', 'Meats, chorizo, creole potatoes, plantain and arepa.', 58000, '{popular}', '[]',
          jsonb_build_object('g', img || '1702827495434-629df15aa136' || q || '1100', 't', img || '1702827495434-629df15aa136' || q || '440'), 4),
        (nid, cid, 'Mesa mexicana', 'Mexican spread', 'Enchiladas, chalupas, fríjoles y carne asada.', 'Enchiladas, chalupas, beans and grilled beef.', 64000, '{}', '[]',
          jsonb_build_object('g', img || '1676081986290-ac79c2968c3f' || q || '1100', 't', img || '1676081986290-ac79c2968c3f' || q || '440'), 5);
      select id into cid from mn_categorias where negocio_id = nid and orden = 2;
      insert into mn_platos (negocio_id, categoria_id, nombre, nombre_en, precio, precio_promo, promo_desde, promo_hasta, etiquetas, orden) values
        (nid, cid, 'Limonada de coco', 'Coconut lemonade', 9000, 7000, '17:00', '19:00', '{popular}', 6),
        (nid, cid, 'Cerveza nacional', 'Local beer', 7000, 5000, '17:00', '19:00', '{}', 7),
        (nid, cid, 'Jugo natural', 'Fresh juice', 6000, null, null, null, '{saludable}', 8);
      select id into cid from mn_categorias where negocio_id = nid and orden = 3;
      insert into mn_platos (negocio_id, categoria_id, nombre, nombre_en, descripcion, precio, etiquetas, orden) values
        (nid, cid, 'Almuerzo ejecutivo', 'Set lunch', 'Sopa, principio, proteína, arroz, ensalada y jugo.', 18000, '{chef}', 9);
    end if;

    -- ───────── TALLERES (órdenes de servicio) ─────────
    if not exists (select 1 from tl_negocios where user_id = u) then
      insert into tl_negocios (user_id, slug, nombre) values (u, case when exists (select 1 from tl_negocios where slug = 'demo-taller-devans') then 'demo-taller-' || left(u::text, 6) else 'demo-taller-devans' end, 'Motores del Valle') returning id into nid;
    else
      select id into nid from tl_negocios where user_id = u;
    end if;
    update tl_negocios set
      descripcion = case when descripcion = '' then 'Mecánica general, frenos, suspensión y diagnóstico electrónico. Carros y motos.' else descripcion end,
      tipo = 'ambos', servicios = case when servicios = '' then E'Mecánica general\nFrenos y suspensión\nDiagnóstico con escáner\nMantenimiento preventivo\nSincronización' else servicios end,
      portada_url = case when portada_url = '' then img || '1625047509168-a7026f36de04' || q || '1600' else portada_url end,
      color_marca = case when color_marca = '' then '#1d4ed8' else color_marca end, fuente = 'deportiva',
      ciudad = 'Cali', direccion = coalesce(nullif(direccion, ''), 'Cra. 1 # 45-20, La Flora'), horario = coalesce(nullif(horario, ''), 'Lun a vie 7 am – 6 pm · Sáb 8 am – 1 pm'),
      whatsapp = coalesce(nullif(whatsapp, ''), '573127921501'), prefijo = 'OT',
      plan = 'activo', nivel = 'pro', activo_hasta = hasta
    where id = nid;
    if not exists (select 1 from tl_mecanicos where negocio_id = nid) then
      insert into tl_mecanicos (negocio_id, nombre, especialidad, foto, orden) values
        (nid, 'Jhon Fredy', 'Motor y sincronización', img || '1615906655593-ad0386982a0f?auto=format&fit=crop&crop=faces&w=480&h=480&q=80', 0),
        (nid, 'Diego Arango', 'Frenos y suspensión', img || '1530046339160-ce3e530c7d2f?auto=format&fit=crop&crop=faces&w=480&h=480&q=80', 1),
        (nid, 'Andrés Rojas', 'Electricidad y escáner', img || '1625047509248-ec889cbff17f?auto=format&fit=crop&crop=faces&w=480&h=480&q=80', 2);
    end if;
    if (select count(*) from tl_ordenes where negocio_id = nid) < 4 then
      delete from tl_ordenes where negocio_id = nid;
      insert into tl_ordenes (negocio_id, cliente, telefono, placa, vehiculo, km, motivo, diagnostico, items, fotos, estado, aprobacion, aprobado_en, mecanico_id, proximo_km, proxima_fecha, pagado, creado, entregado_en)
      select nid, o.cliente, o.tel, o.placa, o.veh, o.km, o.motivo, o.dia, o.items::jsonb,
             case when o.foto is null then '[]'::jsonb else jsonb_build_array(jsonb_build_object('g', img || o.foto || q || '1100', 't', img || o.foto || q || '440')) end,
             o.estado, o.apr, case when o.apr is not null then now() - make_interval(hours => o.h - 1) end,
             (select m.id from tl_mecanicos m where m.negocio_id = nid and m.nombre = o.mec),
             case when o.estado = 'entregado' then o.km + 5000 end, case when o.estado = 'entregado' then current_date + 12 end,
             o.estado = 'entregado', now() - make_interval(hours => o.h), case when o.estado = 'entregado' then now() - make_interval(hours => o.h - 3) end
      from (values
        ('Mauricio Lenis', '3184441122', 'FTN730', 'Toyota Hilux 2018', 132000, 'Ruido en la suspensión delantera.', '', '[]', null, 'recibido', null, null, 1),
        ('Jorge Mina', '3017778899', 'BFR27E', 'Yamaha NMAX 2022', 18400, 'No prende en las mañanas.', '', '[]', null, 'diagnostico', null, 'Andrés Rojas', 3),
        ('Pedro Gómez', '3001112233', 'HTX482', 'Mazda 3 2019', 48200, 'Chilla al frenar y vibra el timón.', 'Pastillas delanteras al límite y discos con desgaste irregular.', '[{"t":"rep","d":"Pastillas delanteras","cant":1,"valor":185000},{"t":"rep","d":"Rectificado de discos","cant":1,"valor":90000},{"t":"mo","d":"Mano de obra frenos","cant":1,"valor":70000}]', '1486262715619-67b85e0b08d3', 'cotizado', null, 'Diego Arango', 5),
        ('Laura Restrepo', '3154445566', 'KLM905', 'Renault Duster 2021', 62500, 'Mantenimiento de 60.000 km.', 'Cambio de aceite, filtros y revisión general.', '[{"t":"rep","d":"Aceite 5W-30 sintético","cant":5,"valor":38000},{"t":"rep","d":"Filtro de aceite","cant":1,"valor":32000},{"t":"rep","d":"Filtro de aire","cant":1,"valor":45000},{"t":"mo","d":"Mantenimiento preventivo","cant":1,"valor":90000}]', '1492144534655-ae79c964c9d7', 'reparacion', 'aprobada', 'Jhon Fredy', 8),
        ('Carolina Ruiz', '3109990011', 'JVQ118', 'Chevrolet Onix 2020', 40100, 'Luz de check engine encendida.', 'Bobina del cilindro 2 dañada (código P0302).', '[{"t":"rep","d":"Bobina de encendido","cant":1,"valor":240000},{"t":"mo","d":"Diagnóstico con escáner","cant":1,"valor":50000},{"t":"mo","d":"Instalación","cant":1,"valor":40000}]', '1580273916550-e323be2ae537', 'listo', 'aprobada', 'Andrés Rojas', 26),
        ('Sandra Vélez', '3002223344', 'HTX482', 'Mazda 3 2019', 38000, 'Cambio de aceite.', 'Cambio de aceite y filtro.', '[{"t":"rep","d":"Aceite 5W-30","cant":4,"valor":36000},{"t":"rep","d":"Filtro de aceite","cant":1,"valor":30000},{"t":"mo","d":"Mano de obra","cant":1,"valor":35000}]', null, 'entregado', 'aprobada', 'Jhon Fredy', 1680),
        ('Felipe Ortiz', '3000000001', 'KRT101', 'Kia Picanto 2017', 71000, 'Mantenimiento.', 'Servicio general.', '[{"t":"mo","d":"Servicio general","cant":1,"valor":180000}]', null, 'entregado', 'aprobada', 'Diego Arango', 200),
        ('Marcela Cano', '3000000002', 'KRT102', 'Nissan Versa 2019', 55000, 'Alineación y balanceo.', '', '[{"t":"mo","d":"Alineación y balanceo","cant":1,"valor":90000}]', null, 'entregado', 'aprobada', 'Andrés Rojas', 320)
      ) as o(cliente, tel, placa, veh, km, motivo, dia, items, foto, estado, apr, mec, h)
      order by o.h desc;
    end if;
  end loop;
end $$;

-- Fotos del demo de la agenda (barberos y servicios), se pueden volver a aplicar sin problema
update ag_profesionales p set foto = v.foto from (values
  ('Juan Pablo', 'https://images.unsplash.com/photo-1595152772835-219674b2a8a6?auto=format&fit=crop&crop=faces&w=480&h=480&q=80'),
  ('Sebastián', 'https://images.unsplash.com/photo-1607990281513-2c110a25bd8c?auto=format&fit=crop&crop=faces&w=480&h=480&q=80'),
  ('Valentina', 'https://images.unsplash.com/photo-1677331402102-60c7e54d58c2?auto=format&fit=crop&crop=faces&w=480&h=480&q=80')) v(nombre, foto)
where p.nombre = v.nombre and p.negocio_id in (select id from ag_negocios where user_id in (select user_id from saas_admins));
update ag_servicios s set foto = v.foto from (values
  ('Corte clásico', 'https://images.unsplash.com/photo-1735150949646-f998a2061b82?auto=format&fit=crop&w=480&h=480&q=80'),
  ('Corte + barba', 'https://images.unsplash.com/photo-1673265871836-71ccdd4eabbe?auto=format&fit=crop&w=480&h=480&q=80'),
  ('Arreglo de barba', 'https://images.unsplash.com/photo-1559453252-1634e4c59f20?auto=format&fit=crop&w=480&h=480&q=80'),
  ('Corte infantil', 'https://images.unsplash.com/photo-1758851604809-55716adef5e8?auto=format&fit=crop&w=480&h=480&q=80')) v(nombre, foto)
where s.nombre = v.nombre and s.negocio_id in (select id from ag_negocios where user_id in (select user_id from saas_admins));

select 'catalogo' app, slug, nivel, plan, activo_hasta from negocios where user_id in (select user_id from saas_admins)
union all select 'agenda', slug, nivel, plan, activo_hasta from ag_negocios where user_id in (select user_id from saas_admins)
union all select 'menu', slug, nivel, plan, activo_hasta from mn_negocios where user_id in (select user_id from saas_admins)
union all select 'talleres', slug, nivel, plan, activo_hasta from tl_negocios where user_id in (select user_id from saas_admins);
