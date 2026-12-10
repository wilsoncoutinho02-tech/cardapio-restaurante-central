# Cardápio digital multi-tenant (GitHub + Supabase)

Sistema de cardápio digital para **vários restaurantes** no mesmo banco e
no mesmo site: cada restaurante tem cardápio, mesas, pedidos, configurações
e logins só dele, sem ver dados dos outros. O primeiro é o **Restaurante
Central**; o segundo, de demonstração, é a **Pizzaria Central**. O cliente
chega pelo link do restaurante (`?r=<slug>`); sem `?r`, o padrão é o
Restaurante Central, para os links e QRs atuais não quebrarem.

Cada restaurante tem garçom virtual "Rafa", pedido pela mesa (QR code) ou
pelo WhatsApp, quadro da cozinha em tempo real e painel do administrador —
tudo salvo no Supabase, sem servidor próprio.

**Idioma:** pt-BR · **Tema:** preto e dourado, mesmo padrão dos outros
projetos da ConectAI · **Frontend:** página única `index.html` (HTML/CSS/JS
puro, sem build), publicável como site estático no GitHub Pages.

> **Sem Supabase configurado a página NÃO inventa cardápio nem pedidos.**
> Ela mostra um aviso vermelho no topo ("Supabase não configurado…") e o
> cardápio fica vazio. Isso é de propósito: sem o banco, não há dados reais
> para mostrar. Configure seguindo os passos abaixo.

---

## O que está incluído

### Página pública (só o cardápio — sem abas, sem link para os painéis)
- **Rafa, o garçom virtual:** apresenta o cardápio, recomenda pratos,
  explica o rodízio, horários e pagamentos, direto na página.
- **Cardápio:** categorias, busca, foto, preço, acréscimos e ponto da carne.
  Prato pausado pelo adm some do cardápio.
- **Rodízio (R$ 89,90/pessoa):** só aparece quando o adm liga em
  Ajustes. Pratos marcados como inclusos custam **R$ 0** no pedido de
  rodízio (só os acréscimos são cobrados).
- **Pedido pela mesa (?mesa=N):** o QR code identifica a mesa, ela fica
  travada no fechamento do pedido, com botão "Trocar" se for a mesa errada.
  Sem QR, o cliente escolhe a mesa manualmente. **Não há perguntas de
  retirada/delivery/pagamento nesse fluxo** — a pessoa já está no local.
- **Pedido pelo WhatsApp (?origem=whats):** antes de fechar, o checkout
  pergunta **retirada ou delivery**, **endereço completo** se for delivery
  e **forma de pagamento** (Pix, cartão ou dinheiro, com troco se preciso).
- **Botão flutuante do WhatsApp:** 56px, canto inferior direito, só na
  página pública. A imagem pode ser trocada pelo adm (upload para o
  Storage, com prévia e voltar ao ícone padrão).
- **Dinheiro em centavos inteiros** no banco e no site; totais recalculados
  a partir dos preços do banco.

### Quadro da cozinha — `#/cozinha` (login: papel `kitchen` ou `admin`)
- Colunas **Novos → Preparando → Prontos → Entregues**, com origem
  (Mesa N ou WhatsApp), retirada/delivery, endereço e pagamento.
- **Tempo real:** Supabase Realtime (`postgres_changes` em `orders`) com
  fallback de polling a cada 15 segundos.
- **Impressão de comanda:** térmica 80mm ou A4 normal (`window.print`),
  com restaurante, número e horário do pedido, mesa ou WhatsApp com o nome
  do cliente, rodízio e nº de pessoas, itens, acréscimos, observações em
  destaque e o total.

### Painel do administrador — `#/adm` (login: papel `admin`)
Não há **nenhum link** para o painel na página pública. Acesso só por
endereço direto: `…/cardapio-restaurante-central/#/adm`
(ou `?view=adm`).
- **Pedidos:** lista de todos os pedidos do banco, com totais e impressão.
- **Estatísticas calculadas dos pedidos reais do banco** (nunca de pedidos
  fixos de demonstração).
- **Cardápio:** criar/editar/excluir categorias e pratos (nome, categoria,
  descrição, preço, foto, acréscimos, ponto, incluso no rodízio, pausar).
- **Mesas & QR codes:** cada mesa tem QR gerado automaticamente (biblioteca
  embutida na página, sem CDN externa), com link próprio, botão
  **Baixar QR** e **folha de impressão**. Os QRs usam o endereço público
  real do GitHub Pages, editável em Adm → Mesas/Ajustes.
- **Ajustes:** ligar/desligar o rodízio e o preço por pessoa, número do
  WhatsApp, imagem do botão flutuante, endereço público do cardápio.

### Página interna do WhatsApp · Bolten — `#/whats` (login: papel `admin`)
Simulação do atendimento da Bolten, prompt pronto para colar, roteiro de
teste e botão para a conversa real. Não é o agente em si — o agente vive
na Bolten; esta página é o ambiente de teste/documentação dele.

### Rotas (todas funcionando)
`#/adm`, `#/cozinha`, `#/whats`, `?view=adm|cozinha|whats`, `?mesa=N`,
`?origem=whats`, `?r=<slug>`. No GitHub Pages use sempre o `#`
(`…/#/adm`), porque o Pages não reescreve rotas.

---

## Multi-tenant: vários restaurantes, um só sistema

- **Tabela `restaurants`:** um cadastro por restaurante — `slug` (vai no
  link), nome, frase curta, endereço, horários e WhatsApp. O cliente
  resolve o restaurante pelo `?r=<slug>`; o site aplica nome, endereço,
  horários e WhatsApp dele em todas as telas (título, rodapé, hero,
  cozinha, adm, prompt da Bolten e impressão).
- **Isolamento:** `restaurant_id` em `categories`, `dishes`, `tables`,
  `orders`, `settings` e `profiles`. Todas as leituras do site filtram
  pelo restaurante atual; o insert de pedido carrega o `restaurant_id`
  da URL; as policies RLS só deixam o staff ler/mover pedidos e editar
  cardápio/mesas/settings do próprio restaurante.
- **Master:** `profiles.restaurant_id` **NULL** + role `admin` = master —
  vê e gerencia **todos** os restaurantes; no Adm, aba **Restaurantes**,
  cria restaurantes, edita os dados e troca o restaurante gerenciado
  (a escolha fica salva no navegador). Um admin com `restaurant_id`
  preenchido só vê e edita o restaurante dele; a cozinha (`kitchen`)
  só vê os pedidos do restaurante do perfil dela.
- **Links:** menu público `…/?r=<slug>`; menu do WhatsApp
  `…/?r=<slug>&origem=whats`; QR da mesa `…/?r=<slug>&mesa=N`. Sem `?r`,
  tudo cai no Restaurante Central (`restaurante-central`).
- **Pizzaria Central (demo):** slug `pizzaria-central`, 4 pizzas com
  tamanhos (broto/média/família) e "meia a meia" como acréscimo, esfiha,
  batata com cheddar e bacon, 2 bebidas e 4 mesas. Sem usuários Auth —
  os logins da pizzaria são criados depois (ver "Pendente" abaixo).
- **Realtime:** o canal de pedidos não é filtrado por restaurante ainda
  (melhoria futura); o `loadOrders` com filtro é o que garante o
  isolamento na tela.

---

## Arquitetura

```
Navegador (cliente / cozinha / adm)
   │  @supabase/supabase-js via CDN (anon key, config.js)
   ▼
Supabase (plano grátis, região São Paulo)
   ├─ Postgres: categories, dishes, tables, orders, settings, profiles
   ├─ Storage: bucket público "cardapio-images" (fotos dos pratos e do botão)
   ├─ Auth: login por e-mail + senha; papel em profiles (admin | kitchen)
   └─ Realtime: canal "orders-live" (postgres_changes em orders)
```

- **Frontend:** `index.html` + `config.js` + `assets/` (fotos). Sem build.
- **Backend / banco:** Supabase. Não há servidor próprio para manter.

---

## Passo a passo para colocar no ar

### 1) Criar o projeto gratuito no Supabase
1. Acesse https://supabase.com e crie uma conta (e-mail ou GitHub).
2. **New project** → nome, ex.: `cardapio-restaurante-central` → senha forte
   para o banco → região **São Paulo (`sa-east-1`)**, se disponível.
3. Aguarde o projeto ficar pronto (1–2 minutos).

### 2) Rodar o `schema.sql`
1. No Supabase, abra **SQL Editor** → **New query**.
2. Copie todo o conteúdo de `supabase/schema.sql` e cole.
3. Clique em **Run**. Isso cria as tabelas, índices, políticas de RLS,
   as funções `is_admin()`/`is_staff()` e o bucket `cardapio-images`.
4. Confira em **Table Editor** que apareceram: `categories`, `dishes`,
   `tables`, `orders`, `settings`, `profiles`.

### 2b) Rodar a migração `002_multi_tenant.sql` (multi-tenant)
1. No **SQL Editor** → **New query**, cole todo o
   `supabase/migrations/002_multi_tenant.sql`.
2. Clique em **Run**. Ela cria a tabela `restaurants`, adiciona
   `restaurant_id` a todas as tabelas, transforma todos os dados
   existentes em dados do **Restaurante Central** (criado a partir das
   settings atuais), ajusta as policies RLS por restaurante e cria a
   **Pizzaria Central** de demonstração.
3. A consulta no final mostra as contagens (2 restaurantes, 10 pratos e
   8 mesas no Central, 8 pratos e 4 mesas na pizzaria, 0 pedidos sem
   restaurante). A migração é idempotente: pode rodar duas vezes.
4. **Atenção:** ela também remove as policies "public read orders" e
   "public update orders" que existiam no banco ao vivo (qualquer
   visitante lia e alterava pedidos) e as substitui por policies de
   staff do próprio restaurante.

### 3) Rodar o `seed.sql` (dados de demonstração)
1. No **SQL Editor** → **New query**, cole todo o `supabase/seed.sql`.
   **Rode depois da migração 002** — o seed cria/atualiza o cadastro do
   Restaurante Central na tabela `restaurants` e insere todos os dados
   com o `restaurant_id` dele.
2. Clique em **Run**. Ele cria 4 categorias, 10 pratos, 8 mesas
   (Mesa 1–8) e as configurações — rodízio **desativado** por padrão.
3. A consulta no final do arquivo mostra as contagens
   (4 categorias, 10 pratos, 8 mesas, 9 settings). O seed pode rodar
   duas vezes sem duplicar.

### 4) Ativar o Realtime dos pedidos (cozinha ao vivo)
1. No Supabase, vá em **Database → Replication**.
2. Confirme que a tabela `orders` está na publicação
   `supabase_realtime`. Se não estiver, rode no SQL Editor:
   ```sql
   alter publication supabase_realtime add table public.orders;
   ```
   Sem isso, a cozinha continua funcionando pelo polling de 15s.

### 5) Criar os 2 usuários de login (Auth → Add user)
Não há e-mail nem senha inventados neste projeto: use os e-mails reais
da equipe. Crie **um usuário para o administrador** e **um para a cozinha**.

1. No Supabase, vá em **Authentication → Users** → **Add user** →
   **Create new user**.
2. Preencha **Email** (o e-mail real do administrador) e **Password**
   (uma senha forte, definida por você agora — anote em local seguro).
3. Deixe **Auto Confirm User** marcado (para não depender do e-mail de
   confirmação) e clique em **Create user**.
4. Repita os passos 1–3 para o usuário da **cozinha** (outro e-mail e
   outra senha).
5. Em **Users**, clique em cada usuário criado e **copie o UUID** dele
   (o campo `User UID`) — você vai precisar no passo 6.

### 6) Dar o papel a cada usuário (tabela `profiles`)
Os papéis **não** são criados sozinhos: rode no **SQL Editor**, trocando
os UUIDs pelos que você copiou no passo 5:

```sql
-- Administrador master (restaurant_id NULL = vê e gerencia TODOS os restaurantes)
insert into public.profiles (id, role, restaurant_id)
values ('UUID-DO-ADMIN', 'admin', null);

-- Cozinha do Restaurante Central (só vê e move pedidos dele)
insert into public.profiles (id, role, restaurant_id)
values ('UUID-DA-COZINHA', 'kitchen',
  (select id from public.restaurants where slug = 'restaurante-central'));

-- Admin de um só restaurante (ex.: Pizzaria Central):
insert into public.profiles (id, role, restaurant_id)
values ('UUID-DO-ADMIN-PIZZARIA', 'admin',
  (select id from public.restaurants where slug = 'pizzaria-central'));
```

Para conferir depois:
```sql
select p.id, p.role, u.email
from public.profiles p
join auth.users u on u.id = p.id;
```
Para trocar o papel de alguém depois, use:
```sql
update public.profiles set role = 'admin' where id = 'UUID-DO-USUARIO';
```
> Não existe política de INSERT em `profiles` de propósito: o papel só é
> criado/alterado pelo SQL Editor, para ninguém se auto-promover a admin
> pelo navegador.

### 7) Copiar as chaves para o site
1. No Supabase, vá em **Project Settings → API**.
2. Copie a **Project URL** e a **anon public key**.
3. Na raiz do projeto, copie `config.example.js` para `config.js`
   e preencha:
   ```js
   window.SUPABASE_CONFIG = {
     url: "https://SEU-PROJETO.supabase.co",
     anonKey: "SUA-ANON-KEY"
   };
   ```
4. **Nunca** coloque a `service_role key` no frontend. O `config.js`
   está no `.gitignore` e **não** vai para o GitHub — no deploy, crie o
   `config.js` com as chaves no repositório publicado (ou suba o arquivo
   junto com os demais arquivos estáticos).

### 8) Subir para o GitHub e publicar no GitHub Pages
1. Crie o repositório no GitHub (ex.: `cardapio-restaurante-central`)
   e suba todos os arquivos **exceto** o `config.js` com as chaves reais
   se preferir gerá-lo só no deploy — o site precisa dele para funcionar.
2. **Settings → Pages** → Source: **Deploy from a branch** → branch
   `main`, pasta `/ (root)`.
3. A URL será:
   `https://wilsoncoutinho02-tech.github.io/cardapio-restaurante-central/`
   — é o endereço público que já vem no seed e nos QR codes das mesas.
   Se o usuário/repositório for outro, atualize o endereço em
   **Adm → Mesas** (campo "Endereço público do cardápio") e baixe os QR
   codes novamente.

### 9) Testar
1. Abra a URL pública: o cardápio deve mostrar os 10 pratos do seed,
   com o Rafa se apresentando. O rodízio **não** aparece (desativado).
2. Faça um pedido de teste como cliente (mesa manual) e confira se ele
   aparece na tabela `orders` do Supabase.
3. Abra `…/#/cozinha`, faça login com o usuário da **cozinha** e mova o
   pedido até "Entregue". Teste o botão **Imprimir** (térmica e A4).
4. Abra `…/#/adm`, faça login com o usuário **admin**: ligue o rodízio
   em Ajustes e confira que a seção aparece no cardápio público; crie
   uma mesa e baixe o QR dela; escaneie o QR e confira que a mesa vem
   travada no checkout.
5. Abra `…/?origem=whats` (ou o link que o agente da Bolten libera) e
   confira que o checkout pergunta retirada/delivery, endereço e pagamento.
6. Abra `…/?r=pizzaria-central` e confira o cardápio da pizzaria
   (4 pizzas com tamanhos, esfiha, batata e bebidas); faça um pedido de
   teste e confira que ele aparece só na cozinha da pizzaria e **não**
   na cozinha do Restaurante Central.
7. Apague os pedidos de teste no Supabase (Table Editor → `orders`)
   quando terminar — não há botão de apagar pedido no site, de propósito.

---

## Estrutura de arquivos

```
.
├── index.html                  # Cardápio + Rafa + cozinha + adm + whats
├── config.example.js           # Copie para config.js e preencha
├── config.js                   # (não versionado) URL + anon key
├── .gitignore                  # config.js fora do Git
├── assets/                     # 13 fotos (hero, pratos, rodízio)
├── supabase/
│   ├── schema.sql              # Tabelas, índices, RLS, Storage, Realtime
│   ├── seed.sql                # Restaurante Central: 4 cats, 10 pratos, 8 mesas
│   └── migrations/
│       └── 002_multi_tenant.sql # Tabela restaurants, restaurant_id, RLS por restaurante, Pizzaria Central
└── README.md
```

## Tabelas (Supabase Postgres)

| Tabela | Para quê |
|---|---|
| `restaurants` | Um cadastro por restaurante: `slug` (vai no link), nome, frase curta, endereço, horários, WhatsApp |
| `categories` | Categorias do cardápio: nome, ordem — únicas **por restaurante** |
| `dishes` | Pratos: categoria, nome, descrição, `price_cents`, `photo_url`, `addons` (jsonb), `rodizio_included`, `paused`, ordem |
| `tables` | Mesas: `label` ("Mesa 1"), ordem — únicas **por restaurante** |
| `orders` | Pedidos: `restaurant_id`, `channel` (mesa/whatsapp), `table_id`, `mode` (alacarte/rodizio), `people`, `customer_name`, `items` (jsonb, snapshot com preço), `total_cents`, `status`, `fulfillment`, `address`, `payment`, `change_for`, `notes` |
| `settings` | Chave/valor **por restaurante** (PK `restaurant_id, key`): `rodizio_enabled`, `rodizio_price_cents`, `public_url`, `wa_btn_image_url` (+ chaves legado de identidade, que o site não usa mais) |
| `profiles` | Papel de cada usuário do Auth: `id` (UUID de `auth.users`), `role` (`admin` \| `kitchen`), `restaurant_id` (NULL = master) |

## Segurança (RLS)

- **Leitura pública:** `restaurants`, `categories`, `dishes`, `tables`,
  `settings`. A leitura é aberta e o **site sempre filtra pelo
  restaurante da URL** — a RLS não conhece a URL.
- **Inserção pública:** `orders` (só com `status = 'novo'`,
  `restaurant_id` válido e valores válidos) — é o cliente pedindo, sem login.
- **Leitura/atualização de pedidos:** só logado com papel `admin` ou
  `kitchen` **do restaurante do pedido** (`is_staff()` +
  `can_access_restaurant()`). As antigas policies "public read orders" e
  "public update orders" foram removidas pela migração 002.
- **Escrita de cardápio/mesas/settings:** só `admin` do restaurante
  (`can_admin_restaurant()`); criar/editar/apagar `restaurants`: só o
  master (admin com `restaurant_id` NULL).
- **Storage `cardapio-images`:** leitura pública; upload/alteração/remoção
  só `admin`.
- **Login:** Supabase Auth (e-mail + senha). Não existe mais PIN/código no
  código — os antigos códigos PIN de adm e cozinha foram removidos
  completamente. Sem login, as áreas internas mostram **só a tela de
  login**, nunca o conteúdo.
- A página pública não tem nenhum link para `#/adm`, `#/cozinha` ou
  `#/whats`.

## Custos

- **Supabase grátis:** 500 MB de banco, 1 GB de arquivos, 2 projetos ativos.
  Projetos pausam após 1 semana sem uso — basta reativar no painel.
- **GitHub Pages grátis:** hospedagem do site estático.

## Pendente (multi-tenant)

- Criar os logins da **Pizzaria Central** (Auth → Add user + `profiles`
  com role `admin`/`kitchen` e `restaurant_id` da pizzaria) — precisa da
  sessão do Will no Supabase.
- Verificação ao vivo depois de publicar: abrir `?r=pizzaria-central`,
  pedir na mesa e no WhatsApp e conferir que cai só na cozinha da
  pizzaria; trocar de restaurante no Adm como master; abrir sem `?r` e
  conferir que continua o Restaurante Central.
- Realtime de pedidos filtrado por restaurante (hoje o canal é geral e
  o filtro é na leitura).

## Solução de problemas

| Problema | O que fazer |
|---|---|
| Aviso vermelho "Supabase não configurado" no topo | Falta o `config.js` ou as chaves estão com os placeholders. Ver passo 7. |
| Cardápio vazio mesmo com `config.js` | Confira se o `seed.sql` rodou (passo 3) e se não há erro no console do navegador. |
| Login diz "sem papel cadastrado" | Rode o passo 6 com o UUID certo do usuário. |
| Login diz que o usuário não tem acesso à área | O papel dele não permite aquela área: cozinha não entra no `#/adm` nem no `#/whats`; só `admin` entra. |
| Pedido novo não aparece na cozinha na hora | Confira o Realtime (passo 4); o polling de 15s cobre, mas com atraso. |
| Upload de foto falha | Verifique se o bucket `cardapio-images` é público e se as políticas de Storage do `schema.sql` foram executadas; o usuário precisa ser `admin`. |
| QR code aponta para o endereço errado | Em **Adm → Mesas**, corrija o "Endereço público do cardápio" e baixe os QRs de novo. |
| `#/adm` dá 404 no GitHub Pages | Use `…/cardapio-restaurante-central/#/adm` (com `#`). |
| Pedido feito, mas não salvou no banco | O site avisa na tela. Confira a conexão com o Supabase e as políticas de `orders` (inserção pública). |
