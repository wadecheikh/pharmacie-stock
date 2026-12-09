-- Stock Pharmacie : à exécuter une fois dans Supabase > SQL Editor

create table pharmacies (id uuid primary key default gen_random_uuid(), nom text not null, created_at timestamptz default now());
create table members (
  pharmacie_id uuid references pharmacies on delete cascade,
  user_id uuid references auth.users on delete cascade,
  role text not null check (role in ('pharmacien','vendeur')),
  primary key (pharmacie_id, user_id));
create table invitations (
  pharmacie_id uuid references pharmacies on delete cascade,
  email text not null, primary key (pharmacie_id, email));
create table products (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references pharmacies on delete cascade,
  nom text not null, prix numeric not null default 0, seuil int not null default 0);
create table lots (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references pharmacies on delete cascade,
  product_id uuid not null references products on delete cascade,
  lot text not null, exp date not null, qty int not null default 0 check (qty >= 0),
  unique (product_id, lot));
create table moves (
  id uuid primary key default gen_random_uuid(),
  pharmacie_id uuid not null references pharmacies on delete cascade,
  product_id uuid references products on delete set null,
  type text not null check (type in ('in','out')), qty int not null,
  by uuid default auth.uid(), created_at timestamptz default now());

-- Fonctions d'aide (security definer pour éviter la récursion RLS)
create function my_pharmacies() returns setof uuid language sql stable security definer set search_path = public
  as $$ select pharmacie_id from members where user_id = auth.uid() $$;
create function is_pharmacien(p uuid) returns boolean language sql stable security definer set search_path = public
  as $$ select exists (select 1 from members where user_id = auth.uid() and pharmacie_id = p and role = 'pharmacien') $$;

alter table pharmacies enable row level security;
alter table members enable row level security;
alter table invitations enable row level security;
alter table products enable row level security;
alter table lots enable row level security;
alter table moves enable row level security;

create policy ph_select on pharmacies for select using (id in (select my_pharmacies()));
create policy mb_select on members for select using (pharmacie_id in (select my_pharmacies()));
create policy inv_all on invitations for all using (is_pharmacien(pharmacie_id)) with check (is_pharmacien(pharmacie_id));

-- Produits : tout le monde lit, SEUL le pharmacien crée / modifie (prix) / supprime
create policy pr_select on products for select using (pharmacie_id in (select my_pharmacies()));
create policy pr_insert on products for insert with check (is_pharmacien(pharmacie_id));
create policy pr_update on products for update using (is_pharmacien(pharmacie_id));
create policy pr_delete on products for delete using (is_pharmacien(pharmacie_id));

-- Lots : les vendeurs peuvent lire, ajouter, ajuster ; seul le pharmacien supprime
create policy lt_select on lots for select using (pharmacie_id in (select my_pharmacies()));
create policy lt_insert on lots for insert with check (pharmacie_id in (select my_pharmacies()));
create policy lt_update on lots for update using (pharmacie_id in (select my_pharmacies()));
create policy lt_delete on lots for delete using (is_pharmacien(pharmacie_id));

create policy mv_select on moves for select using (pharmacie_id in (select my_pharmacies()));
create policy mv_insert on moves for insert with check (pharmacie_id in (select my_pharmacies()));

-- Création d'une pharmacie par son pharmacien
create function creer_pharmacie(p_nom text) returns uuid language plpgsql security definer set search_path = public as $$
declare id uuid;
begin
  if auth.uid() is null then raise exception 'Non connecté'; end if;
  insert into pharmacies(nom) values (p_nom) returning pharmacies.id into id;
  insert into members values (id, auth.uid(), 'pharmacien');
  return id;
end $$;

-- Un vendeur invité rejoint la pharmacie à sa première connexion
create function rejoindre() returns void language plpgsql security definer set search_path = public as $$
begin
  insert into members select pharmacie_id, auth.uid(), 'vendeur' from invitations
    where lower(email) = lower(auth.jwt() ->> 'email') on conflict do nothing;
  delete from invitations where lower(email) = lower(auth.jwt() ->> 'email');
end $$;

-- Entrée / sortie atomique (sortie = lots qui périment en premier)
create function mouvement(p_product uuid, p_type text, p_qty int, p_lot text default null, p_exp date default null)
returns void language plpgsql as $$
declare ph uuid; r int := p_qty; l record; t int;
begin
  select pharmacie_id into ph from products where id = p_product;
  if ph is null then raise exception 'Produit introuvable'; end if;
  if p_qty < 1 then raise exception 'Quantité invalide'; end if;
  if p_type = 'in' then
    insert into lots(pharmacie_id, product_id, lot, exp, qty) values (ph, p_product, p_lot, p_exp, p_qty)
    on conflict (product_id, lot) do update set qty = lots.qty + excluded.qty, exp = excluded.exp;
  elsif p_type = 'out' then
    if coalesce((select sum(qty) from lots where product_id = p_product and exp >= current_date), 0) < p_qty
      then raise exception 'Stock insuffisant'; end if;
    for l in select * from lots where product_id = p_product and exp >= current_date and qty > 0 order by exp for update loop
      t := least(r, l.qty);
      update lots set qty = qty - t where id = l.id;
      r := r - t; exit when r = 0;
    end loop;
  else raise exception 'Type invalide'; end if;
  insert into moves(pharmacie_id, product_id, type, qty) values (ph, p_product, p_type, p_qty);
end $$;
