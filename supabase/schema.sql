-- ============================================================================
-- Cardápio — Restaurante Central — Supabase schema
-- Rode este arquivo inteiro no SQL Editor do Supabase (New query -> Run).
-- Depois rode supabase/seed.sql para os dados de demonstração.
-- Dinheiro sempre em centavos inteiros (ex.: 8990 = R$ 89,90).
-- ============================================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- CATEGORIES — categorias do cardápio
-- ---------------------------------------------------------------------------
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  constraint categories_name_unique unique (name)
);
create index if not exists categories_sort_idx on public.categories (sort);

-- ---------------------------------------------------------------------------
-- DISHES — pratos
-- addons (jsonb): grupos de opções, ex.:
--   [{"name":"Acréscimos","type":"check","opts":[{"n":"Farofa","p":600}]},
--    {"name":"Ponto da carne","type":"radio","opts":[{"n":"Ao ponto","p":0}]}]
-- "p" é o preço do acréscimo EM CENTAVOS. "type" é "check" ou "radio".
-- photo_url: URL da foto (Storage "cardapio-images" ou assets/ do repositório).
-- ---------------------------------------------------------------------------
create table if not exists public.dishes (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories (id) on delete restrict,
  name text not null,
  description text not null default '',
  price_cents int not null default 0 check (price_cents >= 0),
  photo_url text,
  addons jsonb not null default '[]'::jsonb,
  rodizio_included boolean not null default false,
  paused boolean not null default false,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists dishes_category_sort_idx on public.dishes (category_id, sort);
create index if not exists dishes_paused_idx on public.dishes (paused);

-- ---------------------------------------------------------------------------
-- TABLES — mesas (label ex.: "Mesa 1")
-- ---------------------------------------------------------------------------
create table if not exists public.tables (
  id uuid primary key default gen_random_uuid(),
  label text not null,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  constraint tables_label_unique unique (label)
);
create index if not exists tables_sort_idx on public.tables (sort);

-- ---------------------------------------------------------------------------
-- ORDERS — pedidos
-- channel: 'mesa' | 'whatsapp'
-- mode: 'alacarte' | 'rodizio'
-- status: 'novo' | 'preparando' | 'pronto' | 'entregue' | 'cancelado'
-- fulfillment: 'retirada' | 'delivery' | null (só faz sentido no WhatsApp)
-- payment: 'pix' | 'cartao' | 'dinheiro' | null
-- items (jsonb): snapshot do pedido com o preço da hora da compra, ex.:
--   [{"name":"Picanha na Brasa","qty":1,"unit":8990,
--     "addons":["Ao ponto","Farofa +R$ 6,00"],"obs":""}]
-- "unit" é o preço unitário EM CENTAVOS (base + acréscimos, já com o
-- desconto do rodízio aplicado quando for o caso).
-- ---------------------------------------------------------------------------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  channel text not null default 'mesa'
    check (channel in ('mesa', 'whatsapp')),
  table_id uuid references public.tables (id) on delete set null,
  mode text not null default 'alacarte'
    check (mode in ('alacarte', 'rodizio')),
  people int check (people is null or people >= 0),
  customer_name text,
  items jsonb not null default '[]'::jsonb,
  total_cents int not null default 0 check (total_cents >= 0),
  status text not null default 'novo'
    check (status in ('novo', 'preparando', 'pronto', 'entregue', 'cancelado')),
  fulfillment text check (fulfillment is null or fulfillment in ('retirada', 'delivery')),
  address text,
  payment text check (payment is null or payment in ('pix', 'cartao', 'dinheiro')),
  change_for text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists orders_created_idx on public.orders (created_at desc);
create index if not exists orders_status_idx on public.orders (status);
create index if not exists orders_channel_idx on public.orders (channel);

-- ---------------------------------------------------------------------------
-- SETTINGS — chave/valor (rodízio, endereço público, WhatsApp, imagem do botão)
-- Chaves usadas pelo site:
--   rodizio_enabled ("true"/"false"), rodizio_price_cents, public_url,
--   whatsapp_number (só dígitos), whatsapp_display, wa_btn_image_url,
--   restaurant_name, address, hours
-- ---------------------------------------------------------------------------
create table if not exists public.settings (
  key text primary key,
  value text not null default '',
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- PROFILES — papel de cada usuário do Supabase Auth
-- id é o UUID do usuário em auth.users. NÃO há política de INSERT aqui de
-- propósito: o perfil é criado pelo SQL Editor (ver README.md), para ninguém
-- conseguir se auto-promover a admin pelo navegador.
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role text not null check (role in ('admin', 'kitchen')),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- updated_at automático
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists dishes_updated_at on public.dishes;
create trigger dishes_updated_at
  before update on public.dishes
  for each row execute function public.set_updated_at();

drop trigger if exists orders_updated_at on public.orders;
create trigger orders_updated_at
  before update on public.orders
  for each row execute function public.set_updated_at();

drop trigger if exists settings_updated_at on public.settings;
create trigger settings_updated_at
  before update on public.settings
  for each row execute function public.set_updated_at();

-- ============================================================================
-- ROW LEVEL SECURITY
-- Público: lê cardápio/mesas/settings e insere pedidos (é o cliente pedindo).
-- Pedidos só são lidos/atualizados por quem está logado (admin ou cozinha).
-- Cardápio/mesas/settings só são escritos por admin.
-- ============================================================================
create or replace function public.is_admin()
returns boolean language sql stable security definer as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

create or replace function public.is_staff()
returns boolean language sql stable security definer as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'kitchen'));
$$;

alter table public.categories enable row level security;
alter table public.dishes enable row level security;
alter table public.tables enable row level security;
alter table public.orders enable row level security;
alter table public.settings enable row level security;
alter table public.profiles enable row level security;

-- Leitura pública do cardápio, das mesas e das configurações
create policy "public read categories" on public.categories
  for select using (true);
create policy "public read dishes" on public.dishes
  for select using (true);
create policy "public read tables" on public.tables
  for select using (true);
create policy "public read settings" on public.settings
  for select using (true);

-- Escrita do cardápio / mesas / settings: só admin
create policy "admin write categories" on public.categories
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admin write dishes" on public.dishes
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admin write tables" on public.tables
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admin write settings" on public.settings
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Pedidos: qualquer visitante pode criar um (o cliente pedindo).
-- Só admin/cozinha leem e movem pedidos. Ninguém apaga pedido pelo site.
create policy "public insert orders" on public.orders
  for insert with check (
    channel in ('mesa', 'whatsapp')
    and mode in ('alacarte', 'rodizio')
    and status = 'novo'
    and total_cents >= 0
  );
create policy "staff read orders" on public.orders
  for select to authenticated using (public.is_staff());
create policy "staff update orders" on public.orders
  for update to authenticated using (public.is_staff()) with check (public.is_staff());

-- Profiles: cada usuário logado lê só o próprio perfil (é assim que o site
-- descobre o papel dele depois do login). Criação/alteração de papel é só
-- pelo SQL Editor — não há policy de insert/update/delete.
create policy "own profile read" on public.profiles
  for select to authenticated using (id = auth.uid());

-- ============================================================================
-- STORAGE — bucket público "cardapio-images"
-- Fotos dos pratos e imagem do botão flutuante do WhatsApp.
-- Leitura pública; upload/alteração/remoção só para admin.
-- ============================================================================
insert into storage.buckets (id, name, public)
values ('cardapio-images', 'cardapio-images', true)
on conflict (id) do nothing;

drop policy if exists "public read cardapio images" on storage.objects;
create policy "public read cardapio images" on storage.objects
  for select using (bucket_id = 'cardapio-images');

drop policy if exists "admin upload cardapio images" on storage.objects;
create policy "admin upload cardapio images" on storage.objects
  for insert to authenticated with check (bucket_id = 'cardapio-images' and public.is_admin());

drop policy if exists "admin update cardapio images" on storage.objects;
create policy "admin update cardapio images" on storage.objects
  for update to authenticated using (bucket_id = 'cardapio-images' and public.is_admin())
  with check (bucket_id = 'cardapio-images' and public.is_admin());

drop policy if exists "admin delete cardapio images" on storage.objects;
create policy "admin delete cardapio images" on storage.objects
  for delete to authenticated using (bucket_id = 'cardapio-images' and public.is_admin());

-- ============================================================================
-- REALTIME — a cozinha recebe pedidos novos sem recarregar a página.
-- (O site também faz polling a cada 15s como fallback.)
-- ============================================================================
-- No painel do Supabase, confirme que a tabela orders está em
-- Database → Replication (publication supabase_realtime). Se não estiver,
-- rode: alter publication supabase_realtime add table public.orders;
-- ============================================================================
