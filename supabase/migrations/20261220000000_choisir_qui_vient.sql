-- ===========================================================================
-- Choisir qui vient
--  * un prénom peut figurer plusieurs fois dans la liste des invités attendus (deux Alex) ;
--  * réglage « Qui peut répondre » : avec require_approval, un prénom tapé qui correspond à un
--    prénom libre de la liste est accepté d'office, les autres réponses attendent l'organisateur.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- Plusieurs fois le même prénom
-- ---------------------------------------------------------------------------
drop index public.invitees_event_name_idx;
create index invitees_event_name_idx on public.invitees (event_id, lower(display_name));

-- ---------------------------------------------------------------------------
-- Réponses à valider
-- ---------------------------------------------------------------------------
alter table public.events add column require_approval boolean not null default false;

create type public.rsvp_approval as enum ('approved', 'pending', 'refused');
-- Les réponses existantes restent acceptées
alter table public.rsvps add column approval public.rsvp_approval not null default 'approved';

-- Quand l'organisateur ne valide plus, les réponses en attente sont acceptées (les refusées le restent)
create or replace function public.accept_pending_rsvps()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.rsvps set approval = 'approved' where event_id = new.id and approval = 'pending';
  return new;
end;
$$;

create trigger events_open_rsvps after update of require_approval on public.events
  for each row when (old.require_approval and not new.require_approval)
  execute function public.accept_pending_rsvps();

-- Un invité rattaché à un prénom de la liste est accepté
create or replace function public.accept_listed_rsvps(p_event_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.rsvps r set approval = 'approved'
  where r.event_id = p_event_id and r.approval = 'pending'
    and exists (select 1 from public.invitees i where i.event_id = r.event_id and i.user_id = r.user_id);
$$;

-- ---------------------------------------------------------------------------
-- Lecture : seules les réponses acceptées comptent pour les invités
-- ---------------------------------------------------------------------------
create or replace function public.get_event(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', e.id,
    'slug', e.slug,
    'title', e.title,
    'description', e.description,
    'starts_at', e.starts_at,
    'ends_at', e.ends_at,
    'location', e.location,
    'cover_url', e.cover_url,
    'theme', e.theme,
    'visibility', e.visibility,
    'show_guest_list', e.show_guest_list,
    'show_counts', e.show_counts,
    'allow_plus_ones', e.allow_plus_ones,
    'require_approval', e.require_approval,
    'cancelled_at', e.cancelled_at,
    'created_at', e.created_at,
    'organizer_name', coalesce(p.display_name, 'Organisateur'),
    'is_organizer', coalesce(e.organizer_id = auth.uid(), false),
    -- null si l'organisateur garde les réponses pour lui
    'counts', case when e.show_counts or e.organizer_id = auth.uid() then (
      select jsonb_build_object(
        'going', coalesce(sum(1 + r.plus_ones) filter (where r.status = 'going'), 0),
        'maybe', coalesce(sum(1 + r.plus_ones) filter (where r.status = 'maybe'), 0),
        'declined', count(*) filter (where r.status = 'declined')
      )
      from public.rsvps r where r.event_id = e.id and r.approval = 'approved'
    ) end,
    'my_rsvp', (
      select jsonb_build_object(
        'status', r.status,
        'display_name', r.display_name,
        'plus_ones', r.plus_ones,
        'approval', r.approval,
        'invitee_id', (
          select i.id from public.invitees i where i.event_id = e.id and i.user_id = auth.uid()
        )
      )
      from public.rsvps r
      where r.event_id = e.id and r.user_id = auth.uid()
    )
  )
  from public.events e
  left join public.profiles p on p.id = e.organizer_id
  where e.slug = p_slug;
$$;

-- Liste des invités : seulement les réponses acceptées, pour tout le monde. L'organisateur lit
-- les réponses en attente ou refusées directement dans rsvps (policy « l'organisateur voit les réponses »).
create or replace function public.get_event_guests(p_slug text)
returns table (display_name text, status public.rsvp_status, plus_ones int, is_me boolean, is_friend boolean, updated_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select r.display_name, r.status, r.plus_ones, coalesce(r.user_id = auth.uid(), false),
         coalesce(public.are_friends(r.user_id, auth.uid()), false), r.updated_at
  from public.events e
  join public.rsvps r on r.event_id = e.id
  where e.slug = p_slug
    and (e.show_guest_list or e.organizer_id = auth.uid())
    and r.approval = 'approved'
  order by r.status, r.created_at;
$$;

-- Invités attendus. L'organisateur les voit tous, avec leur réponse (null : pas encore répondu).
-- Les invités ne voient jamais de réponse ici, et un prénom en plusieurs exemplaires une seule fois
-- (le leur en priorité, sinon un libre) :
--  * réponses à valider : seulement le leur, sinon il suffirait d'appuyer sur un prénom pour être accepté ;
--  * liste des invités publique : les prénoms libres (pour dire « c'est moi ») et le leur ;
--  * réponses privées : tous les prénoms, pris ou non, sinon un prénom qui disparaît trahirait
--    que la personne a répondu.
create or replace function public.get_event_invitees(p_slug text)
returns table (id uuid, display_name text, is_me boolean, status public.rsvp_status)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.display_name, s.is_me, s.status
  from (
    select distinct on (case when e.organizer_id = auth.uid() then i.id::text else lower(i.display_name) end)
           i.id, i.display_name, coalesce(i.user_id = auth.uid(), false) as is_me,
           case when e.organizer_id = auth.uid() then r.status end as status,
           i.created_at
    from public.events e
    join public.invitees i on i.event_id = e.id
    left join public.rsvps r on r.event_id = e.id and r.user_id = i.user_id
    where e.slug = p_slug
      and (
        e.organizer_id = auth.uid()
        or i.user_id = auth.uid()
        or (not e.require_approval and (not e.show_guest_list or i.user_id is null))
      )
    order by case when e.organizer_id = auth.uid() then i.id::text else lower(i.display_name) end,
             coalesce(i.user_id = auth.uid(), false) desc, (i.user_id is null) desc, i.created_at
  ) s
  order by lower(s.display_name), s.created_at;
$$;

-- ---------------------------------------------------------------------------
-- Écriture
-- ---------------------------------------------------------------------------

-- L'organisateur ajoute des prénoms. Un prénom répété N fois veut dire N personnes : on complète
-- jusqu'à N ce qui est déjà dans la liste (un prénom déjà présent n'est pas ajouté une seconde fois).
-- Quelqu'un qui a déjà répondu sous ce prénom y est rattaché, et accepté.
create or replace function public.add_invitees(p_slug text, p_names text[])
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
  v_count int := 0;
  v_name record;
  v_have int;
  v_spelling text;
begin
  select id into v_event_id from public.events where slug = p_slug and organizer_id = auth.uid();
  if v_event_id is null then
    raise exception 'Réservé à l''organisateur' using errcode = '42501';
  end if;
  if coalesce(array_length(p_names, 1), 0) > 200 then
    raise exception 'Trop de prénoms d''un coup' using errcode = '22023';
  end if;

  for v_name in
    select (array_agg(n order by o))[1] as name, count(*)::int as wanted
    from (select left(btrim(x), 60) as n, o from unnest(p_names) with ordinality as t(x, o)) s
    where n <> ''
    group by lower(n)
    order by min(o)
  loop
    -- Même orthographe que le prénom déjà dans la liste
    select count(*), coalesce(min(display_name), v_name.name) into v_have, v_spelling from public.invitees
    where event_id = v_event_id and lower(display_name) = lower(v_name.name);
    for k in 1..(v_name.wanted - v_have) loop
      insert into public.invitees (event_id, display_name, user_id)
      values (v_event_id, v_spelling, (
        select r.user_id from public.rsvps r
        where r.event_id = v_event_id
          and lower(r.display_name) = lower(v_name.name)
          and not exists (select 1 from public.invitees i where i.event_id = v_event_id and i.user_id = r.user_id)
        order by r.created_at
        limit 1
      ));
      v_count := v_count + 1;
    end loop;
  end loop;

  perform public.accept_listed_rsvps(v_event_id);
  return v_count;
end;
$$;

-- Répondre à un event (compte anonyme accepté)
create or replace function public.rsvp(
  p_slug text,
  p_status public.rsvp_status,
  p_display_name text,
  p_plus_ones int default 0,
  -- Prénom de la liste choisi par l'invité (« c'est moi ») ; null : prénom tapé
  p_invitee_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event public.events;
  v_name text := btrim(p_display_name);
  v_invitee_id uuid;
  v_invitee_user uuid;
  v_free uuid;
  v_approval public.rsvp_approval;
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '28000';
  end if;

  select * into v_event from public.events where slug = p_slug;
  if not found then
    raise exception 'Évènement introuvable' using errcode = 'P0002';
  end if;
  if v_event.cancelled_at is not null then
    raise exception 'Cet évènement est annulé' using errcode = 'P0001';
  end if;

  if p_invitee_id is not null then
    select id, display_name, user_id into v_invitee_id, v_name, v_invitee_user
    from public.invitees
    where id = p_invitee_id and event_id = v_event.id
    for update;
    if v_invitee_id is null then
      raise exception 'Ce prénom n''est plus dans la liste' using errcode = 'P0002';
    end if;
    if v_invitee_user is not null and v_invitee_user <> auth.uid() then
      -- Le même prénom est encore libre ailleurs dans la liste (deux Alex) : c'est celui-là
      select id into v_free from public.invitees
      where event_id = v_event.id and lower(display_name) = lower(v_name) and user_id is null
      order by created_at
      limit 1
      for update;
      if v_free is not null then
        v_invitee_id := v_free;
      elsif v_event.show_guest_list then
        raise exception 'Ce prénom a déjà répondu' using errcode = 'P0001';
      else
        -- Réponses privées : refuser révélerait que ce prénom a répondu. La réponse est enregistrée
        -- sous ce prénom, sans le rattacher (l'organisateur verra deux réponses à ce nom).
        v_invitee_id := null;
      end if;
    end if;
  elsif v_name is not null and v_name <> '' then
    -- Un prénom tapé qui correspond à un invité libre de la liste vaut « c'est moi »
    select id, display_name into v_invitee_id, v_name
    from public.invitees
    where event_id = v_event.id and lower(display_name) = lower(v_name)
      and (user_id is null or user_id = auth.uid())
    order by (user_id is not null) desc, created_at
    limit 1
    for update;
    v_name := coalesce(v_name, btrim(p_display_name));
  end if;

  if v_name is null or v_name = '' then
    raise exception 'Le prénom est requis' using errcode = '22023';
  end if;

  -- Une personne ne peut être qu'un seul prénom de la liste
  update public.invitees set user_id = null
  where event_id = v_event.id and user_id = auth.uid() and id is distinct from v_invitee_id;
  if v_invitee_id is not null then
    update public.invitees set user_id = auth.uid() where id = v_invitee_id;
  end if;

  -- Prénom de la liste (ou organisateur, ou pas de validation) : accepté ; sinon en attente
  v_approval := case
    when not v_event.require_approval or v_event.organizer_id = auth.uid() or v_invitee_id is not null
      then 'approved'
    else 'pending'
  end;

  insert into public.rsvps (event_id, user_id, status, display_name, plus_ones, approval)
  values (
    v_event.id,
    auth.uid(),
    p_status,
    v_name,
    case when v_event.allow_plus_ones and p_status <> 'declined' then greatest(coalesce(p_plus_ones, 0), 0) else 0 end,
    v_approval
  )
  on conflict (event_id, user_id) do update
    set status = excluded.status,
        display_name = excluded.display_name,
        plus_ones = excluded.plus_ones,
        -- Une décision de l'organisateur (acceptée, refusée) ne change pas quand l'invité modifie sa réponse
        approval = case when public.rsvps.approval = 'pending' then excluded.approval else public.rsvps.approval end;

  -- Retient le prénom pour les prochaines réponses
  update public.profiles set display_name = v_name
  where id = auth.uid() and display_name is null;
end;
$$;

-- L'organisateur accepte ou refuse une réponse
create or replace function public.set_rsvp_approval(p_slug text, p_user_id uuid, p_approval public.rsvp_approval)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
begin
  select id into v_event_id from public.events where slug = p_slug and organizer_id = auth.uid();
  if v_event_id is null then
    raise exception 'Réservé à l''organisateur' using errcode = '42501';
  end if;
  if p_approval = 'pending' then
    raise exception 'Accepter ou refuser' using errcode = '22023';
  end if;
  update public.rsvps set approval = p_approval where event_id = v_event_id and user_id = p_user_id;
  if not found then
    raise exception 'Réponse introuvable' using errcode = 'P0002';
  end if;
end;
$$;

-- L'organisateur invite des amis : ils deviennent des invités attendus déjà reconnus,
-- et l'évènement apparaît dans leurs invitations avant même qu'ils répondent.
create or replace function public.invite_friends(p_slug text, p_user_ids uuid[])
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_id uuid;
  v_friend record;
  v_count int := 0;
begin
  select id into v_event_id from public.events where slug = p_slug and organizer_id = auth.uid();
  if v_event_id is null then
    raise exception 'Réservé à l''organisateur' using errcode = '42501';
  end if;
  for v_friend in
    select distinct o.id, btrim(p.display_name) as name
    from unnest(p_user_ids) as o(id)
    join public.profiles p on p.id = o.id
    where public.are_friends(o.id, auth.uid())
      and btrim(coalesce(p.display_name, '')) <> ''
      and not exists (select 1 from public.invitees i where i.event_id = v_event_id and i.user_id = o.id)
  loop
    -- Le même prénom, encore libre, est déjà dans la liste : c'est lui. Sinon un prénom de plus
    -- (un homonyme déjà pris donne deux fois le même prénom).
    update public.invitees set user_id = v_friend.id
    where id = (
      select id from public.invitees
      where event_id = v_event_id and lower(display_name) = lower(v_friend.name) and user_id is null
      order by created_at
      limit 1
    );
    if not found then
      insert into public.invitees (event_id, display_name, user_id)
      values (v_event_id, left(v_friend.name, 60), v_friend.id);
    end if;
    v_count := v_count + 1;
  end loop;
  perform public.accept_listed_rsvps(v_event_id);
  return v_count;
end;
$$;

-- Suggestions d'amis : seulement les réponses acceptées
create or replace function public.friend_suggestions()
returns table (user_id uuid, display_name text, shared_events int)
language sql
stable
security definer
set search_path = ''
as $$
  with mine as (
    select e.id, e.organizer_id, e.show_guest_list from public.events e
    where e.organizer_id = auth.uid()
    union
    select e.id, e.organizer_id, e.show_guest_list from public.events e
    join public.rsvps r on r.event_id = e.id and r.user_id = auth.uid() and r.status <> 'declined'
      and r.approval = 'approved'
  ), people as (
    select m.id as event_id, m.organizer_id as user_id from mine m
    union
    select m.id, r.user_id from mine m
    join public.rsvps r on r.event_id = m.id and r.status <> 'declined' and r.approval = 'approved'
    where m.show_guest_list or m.organizer_id = auth.uid()
  )
  select pe.user_id, coalesce(p.display_name, 'Sans prénom'), count(distinct pe.event_id)::int
  from people pe
  join auth.users u on u.id = pe.user_id and not u.is_anonymous
  left join public.profiles p on p.id = pe.user_id
  where public.is_registered()
    and pe.user_id <> auth.uid()
    and public.friend_state(pe.user_id) is null
  group by pe.user_id, p.display_name
  order by 3 desc, 2
  limit 20;
$$;

-- Fusion invité -> compte : comme avant, la décision de l'organisateur suit la réponse
-- (acceptée si l'une des deux l'était).
create or replace function public.merge_anonymous_user(p_token text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_anon uuid;
  v_count int;
  v_updated int;
  -- Évènements où la réponse anonyme l'emporte sur celle du compte, et où elle est gardée
  v_won uuid[];
  v_kept uuid[];
  v_event uuid;
begin
  if not public.is_registered() then
    raise exception 'Compte inscrit requis' using errcode = '28000';
  end if;

  delete from public.merge_tokens
  where token = p_token and expires_at > now()
  returning anon_user_id into v_anon;

  if v_anon is null or v_anon = auth.uid() then
    return 0;
  end if;

  v_won := array(
    select a.event_id from public.rsvps a
    join public.rsvps r on r.event_id = a.event_id and r.user_id = auth.uid()
    where a.user_id = v_anon and a.updated_at > r.updated_at
  );
  v_kept := v_won || array(
    select a.event_id from public.rsvps a
    where a.user_id = v_anon
      and not exists (select 1 from public.rsvps r where r.event_id = a.event_id and r.user_id = auth.uid())
  );

  -- Même évènement des deux côtés : la réponse la plus récente gagne
  update public.rsvps r
  set status = a.status, display_name = a.display_name, plus_ones = a.plus_ones,
      approval = case
        when 'approved' in (r.approval, a.approval) then 'approved'::public.rsvp_approval
        when 'refused' in (r.approval, a.approval) then 'refused'::public.rsvp_approval
        else 'pending'::public.rsvp_approval
      end
  from public.rsvps a
  where a.user_id = v_anon
    and r.user_id = auth.uid()
    and r.event_id = a.event_id
    and a.updated_at > r.updated_at;
  get diagnostics v_updated = row_count;

  -- Récupère les réponses qui n'existent pas encore sur le compte inscrit
  update public.rsvps r set user_id = auth.uid()
  where r.user_id = v_anon
    and not exists (
      select 1 from public.rsvps r2 where r2.event_id = r.event_id and r2.user_id = auth.uid()
    );
  get diagnostics v_count = row_count;
  v_count := v_count + v_updated;

  delete from public.rsvps where user_id = v_anon;

  -- Le « c'est moi » suit la réponse gardée : celui du compte est libéré là où la réponse anonyme
  -- l'emporte (ou là où elle apporte son propre prénom), puis celui de l'anonyme le remplace.
  update public.invitees i set user_id = null
  where i.user_id = auth.uid()
    and (
      i.event_id = any(v_won)
      or (i.event_id = any(v_kept)
          and exists (select 1 from public.invitees i2 where i2.event_id = i.event_id and i2.user_id = v_anon))
    );
  update public.invitees set user_id = auth.uid()
  where user_id = v_anon and event_id = any(v_kept);
  update public.invitees set user_id = null where user_id = v_anon;

  foreach v_event in array v_kept loop
    perform public.accept_listed_rsvps(v_event);
  end loop;

  update public.profiles p set display_name = (select display_name from public.profiles where id = v_anon)
  where p.id = auth.uid() and p.display_name is null;

  return v_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- Droits
-- ---------------------------------------------------------------------------
revoke execute on function public.accept_pending_rsvps() from public, anon, authenticated;
revoke execute on function public.accept_listed_rsvps(uuid) from public, anon, authenticated;
revoke execute on function public.set_rsvp_approval(text, uuid, public.rsvp_approval) from public, anon;
grant execute on function public.set_rsvp_approval(text, uuid, public.rsvp_approval) to authenticated;

-- Dupliquer : reprend les prénoms de la liste, chacun autant de fois qu'il y figure (sans dépasser
-- ce qui est déjà dans la liste cible : copier deux fois n'ajoute rien). Un prénom rattaché à un ami
-- de l'organisateur le reste, les autres sont copiés sans rattachement.
create or replace function public.copy_invitees(p_from text, p_to text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_from uuid;
  v_to uuid;
  v_count int;
begin
  select id into v_from from public.events where slug = p_from and public.is_event_organizer(id);
  select id into v_to from public.events where slug = p_to and public.is_event_organizer(id);
  if v_from is null or v_to is null then
    raise exception 'Réservé à l''organisateur' using errcode = '42501';
  end if;
  if v_from = v_to then
    raise exception 'Même évènement' using errcode = '22023';
  end if;
  if exists (select 1 from public.events where id = v_to and cancelled_at is not null) then
    raise exception 'Cet évènement est annulé' using errcode = 'P0001';
  end if;
  insert into public.invitees (event_id, display_name, user_id)
  select v_to, s.display_name,
         case when public.are_friends(s.user_id, auth.uid())
                   and not exists (select 1 from public.invitees t where t.event_id = v_to and t.user_id = s.user_id)
              then s.user_id end
  from (
    select i.display_name, i.user_id, i.created_at,
           row_number() over (partition by lower(i.display_name) order by (i.user_id is not null) desc, i.created_at) as rn
    from public.invitees i
    where i.event_id = v_from
  ) s
  where s.rn > (
    select count(*) from public.invitees t where t.event_id = v_to and lower(t.display_name) = lower(s.display_name)
  )
  order by s.created_at;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;
