-- Compras da casa: banco no Supabase. Rode uma vez no SQL Editor.
create table if not exists public.casas (
  id uuid primary key default gen_random_uuid(),
  chave text unique not null check (length(chave) >= 16),
  nome text default 'Casa'
);
create table if not exists public.itens (
  casa uuid not null references public.casas(id) on delete cascade,
  id text not null,
  nome text not null check (length(nome) between 1 and 60),
  cat text not null default 'Casa e outros' check (length(cat) <= 40),
  status text not null default 'tem' check (status in ('tem','acabando','falta')),
  por text not null default '' check (length(por) <= 30),
  em bigint not null default 0,
  img text not null default '' check (length(img) <= 16),
  primary key (casa, id)
);
-- Ninguém acessa as tabelas direto: só pelas funções abaixo, com a chave da casa.
alter table public.casas enable row level security;
alter table public.itens enable row level security;
revoke all on public.casas, public.itens from anon, authenticated;

create or replace function public._casa(p_chave text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  select id into v from casas where chave = p_chave;
  if v is null then raise exception 'casa_invalida'; end if;
  return v;
end $$;

create or replace function public.listar(p_chave text) returns setof json
language sql security definer set search_path = public as $$
  select json_build_object('id',id,'nome',nome,'cat',cat,'status',status,'por',por,'em',em,'img',img)
  from itens where casa = public._casa(p_chave) order by nome;
$$;

create or replace function public.salvar(p_chave text, p_id text, p_item jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare c uuid := public._casa(p_chave);
begin
  if p_id !~ '^[A-Za-z0-9_-]{1,40}$' then raise exception 'id_invalido'; end if;
  if (select count(*) from itens where casa = c) >= 1000 then raise exception 'lista_cheia'; end if;
  insert into itens (casa,id,nome,cat,status,por,em,img)
  values (c, p_id, p_item->>'nome', coalesce(p_item->>'cat','Casa e outros'), coalesce(p_item->>'status','tem'),
          coalesce(p_item->>'por',''), coalesce((p_item->>'em')::bigint,0), coalesce(p_item->>'img',''))
  on conflict (casa,id) do update set nome=excluded.nome, cat=excluded.cat, status=excluded.status,
     por=excluded.por, em=excluded.em, img=excluded.img;
end $$;

create or replace function public.remover(p_chave text, p_id text) returns void
language sql security definer set search_path = public as $$
  delete from itens where casa = public._casa(p_chave) and id = p_id;
$$;

revoke execute on function public._casa(text) from public, anon, authenticated;
grant execute on function public.listar(text), public.salvar(text,text,jsonb), public.remover(text,text) to anon;
