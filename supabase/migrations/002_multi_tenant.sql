-- ============================================================================
-- 002_multi_tenant.sql — Cardápio multi-tenant (vários restaurantes)
-- Rode DEPOIS do schema.sql + seed.sql, no SQL Editor do Supabase.
-- É IDEMPOTENTE: pode rodar duas vezes sem duplicar nada nem quebrar.
--
-- O QUE MUDA
-- - Nova tabela public.restaurants (um cadastro por restaurante).
-- - Coluna restaurant_id em categories, dishes, tables, orders, settings
--   e profiles. Os dados que já existem passam a pertencer ao
--   Restaurante Central (criado a partir das settings atuais).
-- - settings vira por restaurante: PK passa de (key) para
--   (restaurant_id, key). As chaves antigas de identidade
--   (restaurant_name, address, hours, whatsapp_number, whatsapp_display)
--   continuam na tabela como legado, mas o site passa a ler esses dados
--   da tabela restaurants — não apague as linhas antigas antes de publicar
--   o site novo (elas mantêm o site antigo funcionando se for preciso
--   voltar atrás).
-- - profiles.restaurant_id: NULL = master (vê e gerencia TODOS os
--   restaurantes). Preenchido = acesso só àquele restaurante. O backfill
--   abaixo marca os perfis 'kitchen' existentes como do Restaurante
--   Central e deixa os 'admin' como master (NULL).
-- - Policies RLS passam a respeitar o restaurante: staff só lê/move
--   pedidos do próprio restaurante; escrita de cardápio/mesas/settings
--   só por admin do restaurante. As policies "public read orders" e
--   "public update orders" que existiam no banco ao vivo (leitura e
--   escrita pública de pedidos — exposição de segurança) são removidas
--   aqui e substituídas pelas de staff.
-- - Restaurante de demonstração: Pizzaria Central (slug pizzaria-central),
--   com cardápio próprio (tamanhos por adicional, meia a meia), 4 mesas
--   e settings próprios. NÃO cria usuários Auth — os logins da pizzaria
--   são criados depois no painel do Supabase (Auth → Add user + profiles).
-- ============================================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- 1. TABELA RESTAURANTS
-- ---------------------------------------------------------------------------
create table if not exists public.restaurants (
  id uuid primary key default gen_random_uuid(),
  slug text not null,
  name text not null,
  tagline text not null default '',
  address text not null default '',
  hours text not null default '',
  whatsapp_number text not null default '',
  whatsapp_display text not null default '',
  created_at timestamptz not null default now()
);
create unique index if not exists restaurants_slug_uidx on public.restaurants (slug);

drop trigger if exists restaurants_updated_at on public.restaurants;
create trigger restaurants_updated_at
  before update on public.restaurants
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 2. COLUNA restaurant_id NAS TABELAS (nula primeiro; o backfill preenche)
-- ---------------------------------------------------------------------------
alter table public.categories add column if not exists restaurant_id uuid;
alter table public.dishes     add column if not exists restaurant_id uuid;
alter table public.tables      add column if not exists restaurant_id uuid;
alter table public.orders      add column if not exists restaurant_id uuid;
alter table public.settings    add column if not exists restaurant_id uuid;
alter table public.profiles    add column if not exists restaurant_id uuid;

-- ---------------------------------------------------------------------------
-- 3. BACKFILL: tudo que existe hoje pertence ao Restaurante Central
--    O restaurante é criado a partir das settings atuais (ou dos padrões,
--    se o seed ainda não tiver rodado — ex.: banco novo).
-- ---------------------------------------------------------------------------
do $$
declare
  central_id uuid;
  v_name text; v_addr text; v_hours text; v_wa text; v_disp text;
begin
  select value into v_name from public.settings where key = 'restaurant_name';
  select value into v_addr from public.settings where key = 'address';
  select value into v_hours from public.settings where key = 'hours';
  select value into v_wa   from public.settings where key = 'whatsapp_number';
  select value into v_disp from public.settings where key = 'whatsapp_display';

  insert into public.restaurants (slug, name, tagline, address, hours, whatsapp_number, whatsapp_display)
  values (
    'restaurante-central',
    coalesce(nullif(v_name, ''), 'Restaurante Central'),
    'Cozinha brasileira com alma de brasa',
    coalesce(nullif(v_addr, ''), 'Rua das Flores, 123 — Centro, Bariri/SP'),
    coalesce(nullif(v_hours, ''), 'Ter a dom, 11h às 23h · Fechado às segundas'),
    coalesce(nullif(v_wa, ''), '5514981986482'),
    coalesce(nullif(v_disp, ''), '+55 14 98198-6482')
  )
  on conflict (slug) do nothing;

  select id into central_id from public.restaurants where slug = 'restaurante-central';

  update public.categories set restaurant_id = central_id where restaurant_id is null;
  update public.dishes     set restaurant_id = central_id where restaurant_id is null;
  update public.tables      set restaurant_id = central_id where restaurant_id is null;
  update public.orders      set restaurant_id = central_id where restaurant_id is null;
  update public.settings    set restaurant_id = central_id where restaurant_id is null;
  -- Perfis 'kitchen' passam a pertencer ao Central; 'admin' fica NULL
  -- (master: vê e gerencia todos os restaurantes).
  update public.profiles set restaurant_id = central_id
    where restaurant_id is null and role = 'kitchen';
end $$;

-- ---------------------------------------------------------------------------
-- 4. RESTRIÇÕES (depois do backfill): restaurant_id obrigatório nos dados,
--    exceto profiles (NULL = master). Chaves únicas passam a ser por
--    restaurante. FKs: apagar um restaurante apaga os dados dele; perfis
--    bloqueiam a exclusão (é preciso remover/transferir a equipe antes).
-- ---------------------------------------------------------------------------
alter table public.categories alter column restaurant_id set not null;
alter table public.dishes     alter column restaurant_id set not null;
alter table public.tables      alter column restaurant_id set not null;
alter table public.orders      alter column restaurant_id set not null;
alter table public.settings    alter column restaurant_id set not null;

alter table public.categories drop constraint if exists categories_restaurant_fk;
alter table public.categories add constraint categories_restaurant_fk
  foreign key (restaurant_id) references public.restaurants (id) on delete cascade;
alter table public.dishes drop constraint if exists dishes_restaurant_fk;
alter table public.dishes add constraint dishes_restaurant_fk
  foreign key (restaurant_id) references public.restaurants (id) on delete cascade;
alter table public.tables drop constraint if exists tables_restaurant_fk;
alter table public.tables add constraint tables_restaurant_fk
  foreign key (restaurant_id) references public.restaurants (id) on delete cascade;
alter table public.orders drop constraint if exists orders_restaurant_fk;
alter table public.orders add constraint orders_restaurant_fk
  foreign key (restaurant_id) references public.restaurants (id) on delete cascade;
alter table public.settings drop constraint if exists settings_restaurant_fk;
alter table public.settings add constraint settings_restaurant_fk
  foreign key (restaurant_id) references public.restaurants (id) on delete cascade;
alter table public.profiles drop constraint if exists profiles_restaurant_fk;
alter table public.profiles add constraint profiles_restaurant_fk
  foreign key (restaurant_id) references public.restaurants (id) on delete restrict;

-- Nome de categoria e rótulo de mesa passam a ser únicos POR restaurante
-- (antes eram únicos no mundo todo — dois restaurantes não podiam ter,
-- por exemplo, uma categoria "Pizzas" e uma "Mesa 1" ao mesmo tempo).
alter table public.categories drop constraint if exists categories_name_unique;
create unique index if not exists categories_restaurant_name_uidx
  on public.categories (restaurant_id, name);
alter table public.tables drop constraint if exists tables_label_unique;
create unique index if not exists tables_restaurant_label_uidx
  on public.tables (restaurant_id, label);

-- settings: PK (key) -> PK (restaurant_id, key)
alter table public.settings drop constraint if exists settings_pkey;
do $$
begin
  if not exists (select 1 from pg_constraint
                 where conrelid = 'public.settings'::regclass and contype = 'p') then
    alter table public.settings add primary key (restaurant_id, key);
  end if;
end $$;

create index if not exists categories_restaurant_idx on public.categories (restaurant_id);
create index if not exists dishes_restaurant_idx     on public.dishes (restaurant_id);
create index if not exists tables_restaurant_idx     on public.tables (restaurant_id);
create index if not exists orders_restaurant_idx     on public.orders (restaurant_id);
create index if not exists settings_restaurant_idx   on public.settings (restaurant_id);
create index if not exists profiles_restaurant_idx   on public.profiles (restaurant_id);

-- ---------------------------------------------------------------------------
-- 5. FUNÇÕES DE ACESSO (RLS)
--    my_restaurant_id(): restaurante do perfil logado (NULL = master/sem perfil)
--    is_master(): admin com restaurant_id NULL — vê e gerencia tudo
--    can_access_restaurant(rid): master ou dono daquele restaurante
--    can_admin_restaurant(rid): admin (master ou do restaurante) — para escrita
-- ---------------------------------------------------------------------------
create or replace function public.my_restaurant_id()
returns uuid language sql stable security definer as $$
  select restaurant_id from public.profiles where id = auth.uid();
$$;

create or replace function public.is_master()
returns boolean language sql stable security definer as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'admin' and restaurant_id is null);
$$;

create or replace function public.can_access_restaurant(rid uuid)
returns boolean language sql stable security definer as $$
  select public.is_master() or public.my_restaurant_id() = rid;
$$;

create or replace function public.can_admin_restaurant(rid uuid)
returns boolean language sql stable security definer as $$
  select public.is_admin() and public.can_access_restaurant(rid);
$$;

-- ---------------------------------------------------------------------------
-- 6. RLS — RESTAURANTS
--    Leitura pública (nome, endereço, horários e WhatsApp são dados
--    públicos do negócio — é assim que o cliente resolve ?r=<slug>).
--    Criar/apagar: só master. Editar: master ou admin do restaurante.
-- ---------------------------------------------------------------------------
alter table public.restaurants enable row level security;

drop policy if exists "public read restaurants" on public.restaurants;
create policy "public read restaurants" on public.restaurants
  for select using (true);

drop policy if exists "master insert restaurants" on public.restaurants;
create policy "master insert restaurants" on public.restaurants
  for insert to authenticated with check (public.is_master());

drop policy if exists "admin update restaurants" on public.restaurants;
create policy "admin update restaurants" on public.restaurants
  for update to authenticated
  using (public.is_master() or (public.is_admin() and public.my_restaurant_id() = id))
  with check (public.is_master() or (public.is_admin() and public.my_restaurant_id() = id));

drop policy if exists "master delete restaurants" on public.restaurants;
create policy "master delete restaurants" on public.restaurants
  for delete to authenticated using (public.is_master());

-- ---------------------------------------------------------------------------
-- 7. RLS — CARDÁPIO / MESAS / SETTINGS (escrita passa a respeitar o
--    restaurante; a leitura pública continua aberta e o SITE sempre
--    filtra pelo restaurante da URL — a RLS não conhece a URL).
-- ---------------------------------------------------------------------------
drop policy if exists "admin write categories" on public.categories;
create policy "admin write categories" on public.categories
  for all to authenticated
  using (public.can_admin_restaurant(restaurant_id))
  with check (public.can_admin_restaurant(restaurant_id));

drop policy if exists "admin write dishes" on public.dishes;
create policy "admin write dishes" on public.dishes
  for all to authenticated
  using (public.can_admin_restaurant(restaurant_id))
  with check (public.can_admin_restaurant(restaurant_id));

drop policy if exists "admin write tables" on public.tables;
create policy "admin write tables" on public.tables
  for all to authenticated
  using (public.can_admin_restaurant(restaurant_id))
  with check (public.can_admin_restaurant(restaurant_id));

drop policy if exists "admin write settings" on public.settings;
create policy "admin write settings" on public.settings
  for all to authenticated
  using (public.can_admin_restaurant(restaurant_id))
  with check (public.can_admin_restaurant(restaurant_id));

-- ---------------------------------------------------------------------------
-- 8. RLS — PEDIDOS
--    Insert público: só com restaurant_id válido (a FK garante que o
--    restaurante existe). Leitura/atualização: só staff DO restaurante.
--    Remove as policies "public read orders" e "public update orders"
--    que estavam no banco ao vivo (qualquer visitante lia e alterava
--    pedidos) e as de staff antigas, sem escopo de restaurante.
-- ---------------------------------------------------------------------------
drop policy if exists "public read orders" on public.orders;
drop policy if exists "public update orders" on public.orders;
drop policy if exists "staff read orders" on public.orders;
drop policy if exists "staff update orders" on public.orders;
drop policy if exists "public insert orders" on public.orders;

create policy "public insert orders" on public.orders
  for insert with check (
    channel in ('mesa', 'whatsapp')
    and mode in ('alacarte', 'rodizio')
    and status = 'novo'
    and total_cents >= 0
    and restaurant_id is not null
  );
create policy "staff read orders" on public.orders
  for select to authenticated
  using (public.is_staff() and public.can_access_restaurant(restaurant_id));
create policy "staff update orders" on public.orders
  for update to authenticated
  using (public.is_staff() and public.can_access_restaurant(restaurant_id))
  with check (public.is_staff() and public.can_access_restaurant(restaurant_id));

-- ---------------------------------------------------------------------------
-- 9. DEMO: PIZZARIA CENTRAL (slug pizzaria-central)
--    Cardápio próprio curto. Tamanhos são um grupo "radio" de acréscimos
--    (o preço base é o da broto; média/família somam no total — é assim
--    que o carrinho já calcula adicionais). "Meia a meia" é um acréscimo
--    com instrução para escrever o 2º sabor na observação do pedido.
--    Sem fotos (o site mostra o placeholder) e sem usuários Auth.
-- ---------------------------------------------------------------------------
do $$
declare
  pz_id uuid;
  cat_pizzas uuid;
  cat_entradas_pz uuid;
  cat_bebidas_pz uuid;
begin
  insert into public.restaurants (slug, name, tagline, address, hours, whatsapp_number, whatsapp_display)
  values (
    'pizzaria-central',
    'Pizzaria Central',
    'Pizza na brasa, do broto à família',
    'Rua das Flores, 456 — Centro, Bariri/SP',
    'Ter a dom, 18h às 23h',
    '5514981986482',
    '+55 14 98198-6482'
  )
  on conflict (slug) do nothing;

  select id into pz_id from public.restaurants where slug = 'pizzaria-central';

  insert into public.categories (restaurant_id, name, sort) values
    (pz_id, 'Pizzas', 1), (pz_id, 'Entradas', 2), (pz_id, 'Bebidas', 3)
  on conflict (restaurant_id, name) do nothing;

  select id into cat_pizzas       from public.categories where restaurant_id = pz_id and name = 'Pizzas';
  select id into cat_entradas_pz  from public.categories where restaurant_id = pz_id and name = 'Entradas';
  select id into cat_bebidas_pz   from public.categories where restaurant_id = pz_id and name = 'Bebidas';

  delete from public.dishes where restaurant_id = pz_id and name in (
    'Pizza Margherita', 'Pizza Calabresa', 'Pizza Portuguesa',
    'Pizza Frango c/ Catupiry', 'Esfiha de Carne', 'Batata Frita c/ Cheddar e Bacon',
    'Refrigerante Lata', 'Água Mineral');

  insert into public.dishes
    (restaurant_id, category_id, name, description, price_cents, photo_url, addons, rodizio_included, paused, sort)
  values
    (pz_id, cat_pizzas, 'Pizza Margherita',
     'Molho de tomate, mussarela fresca e manjericão. Preço da broto — escolha o tamanho nos acréscimos.',
     3490, null,
     '[{"name":"Tamanho","type":"radio","opts":[{"n":"Broto (4 fatias)","p":0},{"n":"Média (6 fatias)","p":1500},{"n":"Família (8 fatias)","p":2500}]},{"name":"Meia a meia","type":"check","opts":[{"n":"Meia a meia — escreva o 2º sabor na observação","p":500}]},{"name":"Borda","type":"check","opts":[{"n":"Borda recheada de catupiry","p":800}]}]'::jsonb,
     false, false, 1),

    (pz_id, cat_pizzas, 'Pizza Calabresa',
     'Calabresa, cebola, mussarela e orégano. Preço da broto — escolha o tamanho nos acréscimos.',
     3690, null,
     '[{"name":"Tamanho","type":"radio","opts":[{"n":"Broto (4 fatias)","p":0},{"n":"Média (6 fatias)","p":1500},{"n":"Família (8 fatias)","p":2500}]},{"name":"Meia a meia","type":"check","opts":[{"n":"Meia a meia — escreva o 2º sabor na observação","p":500}]},{"name":"Borda","type":"check","opts":[{"n":"Borda recheada de catupiry","p":800}]}]'::jsonb,
     false, false, 2),

    (pz_id, cat_pizzas, 'Pizza Portuguesa',
     'Presunto, ovo, cebola, ervilha, mussarela e orégano. Preço da broto — escolha o tamanho nos acréscimos.',
     3990, null,
     '[{"name":"Tamanho","type":"radio","opts":[{"n":"Broto (4 fatias)","p":0},{"n":"Média (6 fatias)","p":1500},{"n":"Família (8 fatias)","p":2500}]},{"name":"Meia a meia","type":"check","opts":[{"n":"Meia a meia — escreva o 2º sabor na observação","p":500}]},{"name":"Borda","type":"check","opts":[{"n":"Borda recheada de catupiry","p":800}]}]'::jsonb,
     false, false, 3),

    (pz_id, cat_pizzas, 'Pizza Frango c/ Catupiry',
     'Frango desfiado com catupiry original e milho. Preço da broto — escolha o tamanho nos acréscimos.',
     3890, null,
     '[{"name":"Tamanho","type":"radio","opts":[{"n":"Broto (4 fatias)","p":0},{"n":"Média (6 fatias)","p":1500},{"n":"Família (8 fatias)","p":2500}]},{"name":"Meia a meia","type":"check","opts":[{"n":"Meia a meia — escreva o 2º sabor na observação","p":500}]},{"name":"Borda","type":"check","opts":[{"n":"Borda recheada de catupiry","p":800}]}]'::jsonb,
     false, false, 4),

    (pz_id, cat_entradas_pz, 'Esfiha de Carne',
     'Esfiha de carne moída temperada, assada na hora. Preço por unidade.',
     800, null, '[]'::jsonb, false, false, 1),

    (pz_id, cat_entradas_pz, 'Batata Frita c/ Cheddar e Bacon',
     'Batata frita crocante com cheddar cremoso e bacon crocante por cima.',
     2490, null, '[]'::jsonb, false, false, 2),

    (pz_id, cat_bebidas_pz, 'Refrigerante Lata',
     'Refrigerante lata 350ml. Consulte os sabores disponíveis.',
     800, null, '[]'::jsonb, false, false, 1),

    (pz_id, cat_bebidas_pz, 'Água Mineral',
     'Água mineral sem gás 500ml.',
     600, null, '[]'::jsonb, false, false, 2);

  insert into public.tables (restaurant_id, label, sort)
    select pz_id, 'Mesa ' || g, g from generate_series(1, 4) g
  on conflict (restaurant_id, label) do nothing;

  insert into public.settings (restaurant_id, key, value) values
    (pz_id, 'rodizio_enabled', 'false'),
    (pz_id, 'rodizio_price_cents', '8990'),
    (pz_id, 'public_url', 'https://wilsoncoutinho02-tech.github.io/cardapio-restaurante-central/'),
    (pz_id, 'wa_btn_image_url', '')
  on conflict (restaurant_id, key) do update set value = excluded.value;
end $$;

-- Conferência rápida (o resultado aparece no SQL Editor):
select 'restaurantes' as o_que, count(*) as qtd from public.restaurants
union all select 'categorias (central)', count(*) from public.categories
  where restaurant_id = (select id from public.restaurants where slug = 'restaurante-central')
union all select 'pratos (central)', count(*) from public.dishes
  where restaurant_id = (select id from public.restaurants where slug = 'restaurante-central')
union all select 'mesas (central)', count(*) from public.tables
  where restaurant_id = (select id from public.restaurants where slug = 'restaurante-central')
union all select 'categorias (pizzaria)', count(*) from public.categories
  where restaurant_id = (select id from public.restaurants where slug = 'pizzaria-central')
union all select 'pratos (pizzaria)', count(*) from public.dishes
  where restaurant_id = (select id from public.restaurants where slug = 'pizzaria-central')
union all select 'mesas (pizzaria)', count(*) from public.tables
  where restaurant_id = (select id from public.restaurants where slug = 'pizzaria-central')
union all select 'pedidos sem restaurante', count(*) from public.orders
  where restaurant_id is null;
