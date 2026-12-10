-- ============================================================================
-- Cardápio — Restaurante Central — seed.sql (dados de demonstração)
-- Rode DEPOIS do schema.sql, no SQL Editor do Supabase (New query -> Run).
-- Restaurante Central — Rua das Flores, 123 — Centro, Bariri/SP
-- Ter a dom, 11h às 23h. Rodízio DESATIVADO por padrão (o adm liga no painel).
-- Preços em centavos inteiros. Fotos: arquivos em assets/ do repositório
-- (o Dadinho usa a foto da bruschetta, a mais próxima que existe; o adm pode
-- trocar qualquer foto no painel). Refrigerante e água não têm foto — o site
-- mostra um placeholder no lugar.
-- Para recomeçar do zero: apague as linhas destas tabelas e rode de novo
-- (o bloco usa ON CONFLICT / DELETE parcial para poder rodar duas vezes).
-- ============================================================================

do $$
declare
  cat_entradas uuid;
  cat_principais uuid;
  cat_sobremesas uuid;
  cat_bebidas uuid;
begin
  insert into public.categories (name, sort) values
    ('Entradas', 1), ('Principais', 2), ('Sobremesas', 3), ('Bebidas', 4)
  on conflict (name) do nothing;

  select id into cat_entradas   from public.categories where name = 'Entradas';
  select id into cat_principais from public.categories where name = 'Principais';
  select id into cat_sobremesas from public.categories where name = 'Sobremesas';
  select id into cat_bebidas    from public.categories where name = 'Bebidas';

  -- Pratos de demonstração (apaga só os de demonstração antes de inserir,
  -- para o seed poder rodar duas vezes sem duplicar).
  delete from public.dishes where name in (
    'Dadinho de tapioca', 'Picanha na Brasa', 'Feijoada Completa',
    'Frango à Parmegiana', 'Risoto de Camarão', 'Salmão Grelhado',
    'Petit Gâteau', 'Suco Natural', 'Refrigerante Lata', 'Água Mineral');

  insert into public.dishes
    (category_id, name, description, price_cents, photo_url, addons, rodizio_included, paused, sort)
  values
    (cat_entradas, 'Dadinho de tapioca',
     'Dadinhos de tapioca crocantes por fora e cremosos por dentro, com geleia de pimenta e maionese da casa.',
     2890, 'assets/bruschetta.jpg',
     '[{"name":"Acréscimos","type":"check","opts":[{"n":"Geleia de pimenta extra","p":400},{"n":"Maionese da casa","p":300}]}]'::jsonb,
     false, false, 1),

    (cat_principais, 'Picanha na Brasa',
     '300g de picanha assada na brasa, com arroz soltinho, farofa da casa e vinagrete. A queridinha do rodízio também no à la carte.',
     8990, 'assets/picanha.jpg',
     '[{"name":"Ponto da carne","type":"radio","opts":[{"n":"Mal passada","p":0},{"n":"Ao ponto","p":0},{"n":"Bem passada","p":0}]},{"name":"Acréscimos","type":"check","opts":[{"n":"Farofa","p":600},{"n":"Vinagrete","p":400},{"n":"Batata frita extra","p":1200},{"n":"Queijo coalho","p":1400}]}]'::jsonb,
     true, false, 1),

    (cat_principais, 'Feijoada Completa',
     'Feijão preto cozido devagar com carnes nobres, servido com arroz, couve na manteiga, farofa, laranja e vinagrete.',
     5490, 'assets/feijoada.jpg',
     '[]'::jsonb,
     false, false, 2),

    (cat_principais, 'Frango à Parmegiana',
     'Frango à parmegiana com molho de tomate e queijo gratinado, acompanhado de arroz e batata frita.',
     4690, 'assets/frango.jpg',
     '[{"name":"Acréscimos","type":"check","opts":[{"n":"Queijo extra","p":800},{"n":"Trocar fritas por salada (sem custo)","p":0}]}]'::jsonb,
     false, false, 3),

    (cat_principais, 'Risoto de Camarão',
     'Risoto cremoso de camarão com parmesão e um toque de limão siciliano.',
     7290, 'assets/risoto.jpg',
     '[]'::jsonb,
     false, false, 4),

    (cat_principais, 'Salmão Grelhado',
     'Filé de salmão grelhado na chapa com crosta de ervas, arroz soltinho e legumes salteados.',
     6890, 'assets/salmao.jpg',
     '[{"name":"Ponto do salmão","type":"radio","opts":[{"n":"Mal passado","p":0},{"n":"Ao ponto","p":0},{"n":"Bem passado","p":0}]}]'::jsonb,
     true, false, 5),

    (cat_sobremesas, 'Petit Gâteau',
     'Bolinho de chocolate com o centro cremoso escorrendo, servido com sorvete de creme e calda quente.',
     2490, 'assets/petit.jpg',
     '[]'::jsonb,
     false, false, 1),

    (cat_bebidas, 'Suco Natural',
     'Suco natural de laranja espremido na hora, sem açúcar e sem conservantes. 500ml.',
     1290, 'assets/suco.jpg',
     '[]'::jsonb,
     false, false, 1),

    (cat_bebidas, 'Refrigerante Lata',
     'Refrigerante lata 350ml. Consulte os sabores disponíveis.',
     800, null,
     '[]'::jsonb,
     false, false, 2),

    (cat_bebidas, 'Água Mineral',
     'Água mineral sem gás 500ml.',
     600, null,
     '[]'::jsonb,
     false, false, 3);

  -- 8 mesas
  insert into public.tables (label, sort)
    select 'Mesa ' || g, g from generate_series(1, 8) g
  on conflict (label) do nothing;

  -- Configurações (rodízio DESATIVADO por padrão)
  insert into public.settings (key, value) values
    ('restaurant_name', 'Restaurante Central'),
    ('address', 'Rua das Flores, 123 — Centro, Bariri/SP'),
    ('hours', 'Ter a dom, 11h às 23h'),
    ('whatsapp_number', '5514981986482'),
    ('whatsapp_display', '+55 14 98198-6482'),
    ('rodizio_enabled', 'false'),
    ('rodizio_price_cents', '8990'),
    ('public_url', 'https://wilsoncoutinho02-tech.github.io/cardapio-restaurante-central/'),
    ('wa_btn_image_url', '')
  on conflict (key) do update set value = excluded.value;
end $$;

-- Conferência rápida (o resultado aparece no SQL Editor):
select 'categorias' as o_que, count(*) as qtd from public.categories
union all select 'pratos', count(*) from public.dishes
union all select 'mesas', count(*) from public.tables
union all select 'settings', count(*) from public.settings;
