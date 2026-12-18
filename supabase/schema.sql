-- Catálogo multi-negocio · pega TODO esto en Supabase → SQL Editor → Run.
-- Cada negocio (cliente) solo puede ver y editar lo suyo. El público solo lee.

create table if not exists public.negocios (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  slug text not null unique check (slug ~ '^[a-z0-9-]{3,60}$'),
  nombre text not null default '',
  cargo text default '', ciudad text default '', telefono text default '', whatsapp text default '',
  correo text default '', instagram text default '', horario text default '', direccion text default '',
  foto_url text default '', destacado text default '',
  publicado boolean not null default true,
  creado timestamptz not null default now()
);

create table if not exists public.vehiculos (
  id uuid primary key default gen_random_uuid(),
  negocio_id uuid not null references public.negocios(id) on delete cascade,
  ref text not null,
  marca text default '', modelo text default '', tipo text default '', color text default '',
  anio int, km int, precio bigint,
  transmision text default '', combustible text default '', motor text default '', traccion text default '', nota text default '',
  vendido boolean not null default false, oculto boolean not null default false,
  orden int not null default 0,
  fotos jsonb not null default '[]'::jsonb,
  creado timestamptz not null default now(),
  unique (negocio_id, ref)
);
create index if not exists vehiculos_negocio on public.vehiculos(negocio_id, orden);

alter table public.negocios enable row level security;
alter table public.vehiculos enable row level security;

-- Público: lee negocios publicados y sus vehículos no ocultos
create policy "negocios_publico" on public.negocios for select using (publicado);
create policy "vehiculos_publico" on public.vehiculos for select using (
  not oculto and exists (select 1 from public.negocios n where n.id = negocio_id and n.publicado));

-- Dueño: ve y edita solo lo suyo
create policy "negocios_dueno_leer" on public.negocios for select to authenticated using (user_id = auth.uid());
create policy "negocios_dueno_crear" on public.negocios for insert to authenticated with check (user_id = auth.uid());
create policy "negocios_dueno_editar" on public.negocios for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "negocios_dueno_borrar" on public.negocios for delete to authenticated using (user_id = auth.uid());

create policy "vehiculos_dueno_todo" on public.vehiculos for all to authenticated
  using (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid()))
  with check (exists (select 1 from public.negocios n where n.id = negocio_id and n.user_id = auth.uid()));

-- Fotos: bucket público de lectura; cada dueño solo escribe en la carpeta de su negocio
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', true, 5242880, array['image/webp','image/jpeg','image/png'])
on conflict (id) do nothing;

create policy "fotos_leer" on storage.objects for select using (bucket_id = 'fotos');
create policy "fotos_subir" on storage.objects for insert to authenticated with check (
  bucket_id = 'fotos' and (storage.foldername(name))[1] in (select id::text from public.negocios where user_id = auth.uid()));
create policy "fotos_editar" on storage.objects for update to authenticated using (
  bucket_id = 'fotos' and (storage.foldername(name))[1] in (select id::text from public.negocios where user_id = auth.uid()));
create policy "fotos_borrar" on storage.objects for delete to authenticated using (
  bucket_id = 'fotos' and (storage.foldername(name))[1] in (select id::text from public.negocios where user_id = auth.uid()));
