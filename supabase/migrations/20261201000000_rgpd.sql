-- Socle RGPD (chantier 5) : supprimer son compte (ou ses réponses sans compte), télécharger ses
-- données, durées de conservation appliquées chaque nuit. Voir docs/SPECS.md §5 et docs/RGPD.md.

-- ---------------------------------------------------------------------------
-- Supprimer son compte
-- Supprime la ligne auth.users : les cascades effacent le profil, les évènements organisés (avec
-- leurs réponses, infos et listes), les réponses, les amitiés et les jetons de fusion. Les prénoms
-- « c'est moi » sont libérés (on delete set null). Fonctionne aussi pour un invité anonyme.
-- Co-organisateurs (chantier 6) : un évènement créé par lui passera au plus ancien co-organisateur.
-- ---------------------------------------------------------------------------
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '28000';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

-- ---------------------------------------------------------------------------
-- Télécharger ses données : uniquement ce qui concerne la personne connectée.
-- Les réponses des autres invités à ses évènements ne sont pas incluses (ce sont les leurs).
-- Toute nouvelle table liée à un user_id doit être ajoutée ici (messages, objets pris, votes…).
-- ---------------------------------------------------------------------------
create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Connexion requise' using errcode = '28000';
  end if;

  return jsonb_build_object(
    'exporte_le', now(),
    'compte', (
      select jsonb_build_object(
        'email', u.email,
        'sans_compte', u.is_anonymous,
        'cree_le', u.created_at,
        'derniere_connexion', u.last_sign_in_at,
        'prenom', p.display_name,
        'lien_ami', p.friend_code
      )
      from auth.users u
      left join public.profiles p on p.id = u.id
      where u.id = v_uid
    ),
    'evenements_organises', coalesce((
      select jsonb_agg(jsonb_build_object(
        'lien', e.slug,
        'titre', e.title,
        'description', e.description,
        'debut', e.starts_at,
        'fin', e.ends_at,
        'lieu', e.location,
        'theme', e.theme,
        'liste_des_invites_visible', e.show_guest_list,
        'nombre_de_reponses_visible', e.show_counts,
        'accompagnants_autorises', e.allow_plus_ones,
        'annule_le', e.cancelled_at,
        'cree_le', e.created_at,
        'prenoms_attendus', coalesce((
          select jsonb_agg(i.display_name order by i.created_at)
          from public.invitees i where i.event_id = e.id
        ), '[]'::jsonb)
      ) order by e.starts_at)
      from public.events e
      where e.organizer_id = v_uid
    ), '[]'::jsonb),
    'infos_publiees', coalesce((
      select jsonb_agg(jsonb_build_object(
        'evenement', e.slug,
        'type', a.kind,
        'texte', a.body,
        'publiee_le', a.created_at
      ) order by a.created_at)
      from public.announcements a
      join public.events e on e.id = a.event_id
      where a.author_id = v_uid
    ), '[]'::jsonb),
    'reponses', coalesce((
      select jsonb_agg(jsonb_build_object(
        'evenement', e.slug,
        'titre', e.title,
        'debut', e.starts_at,
        'reponse', r.status,
        'prenom', r.display_name,
        'accompagnants', r.plus_ones,
        'c_est_moi', (select i.display_name from public.invitees i where i.event_id = e.id and i.user_id = v_uid),
        'repondu_le', r.created_at,
        'modifiee_le', r.updated_at
      ) order by e.starts_at)
      from public.rsvps r
      join public.events e on e.id = r.event_id
      where r.user_id = v_uid
    ), '[]'::jsonb),
    -- « C'est moi » sans réponse : invité par un ami, pas encore répondu
    'invitations', coalesce((
      select jsonb_agg(jsonb_build_object(
        'evenement', e.slug,
        'titre', e.title,
        'prenom', i.display_name
      ) order by e.starts_at)
      from public.invitees i
      join public.events e on e.id = i.event_id
      where i.user_id = v_uid
        and not exists (select 1 from public.rsvps r where r.event_id = i.event_id and r.user_id = v_uid)
    ), '[]'::jsonb),
    'amis', coalesce((
      select jsonb_agg(jsonb_build_object(
        'prenom', coalesce(p.display_name, 'Sans prénom'),
        'etat', case
                  when f.status = 'accepted' then 'amis'
                  when f.requester_id = v_uid then 'demande envoyée'
                  else 'demande reçue'
                end,
        'depuis', f.created_at
      ) order by f.created_at)
      from public.friendships f
      left join public.profiles p
        on p.id = case when f.requester_id = v_uid then f.addressee_id else f.requester_id end
      where v_uid in (f.requester_id, f.addressee_id)
    ), '[]'::jsonb)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Durées de conservation (validées le 22/11/2026, inscrites dans /confidentialite) :
--  * évènement : supprimé 24 mois après sa date (fin, sinon début), avec tout ce qui en dépend ;
--  * compte anonyme : supprimé 6 mois après la date du dernier évènement auquel il a répondu,
--    ou 30 jours après sa création s'il n'a aucune réponse ;
--  * jetons de fusion expirés : supprimés.
-- Comptes inscrits inactifs depuis 3 ans : attendent l'e-mail d'avertissement (chantier 7).
-- p_now permet de simuler une date dans les tests.
-- ---------------------------------------------------------------------------
create or replace function public.apply_retention(p_now timestamptz default now())
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_events int;
  v_guests int;
  v_tokens int;
begin
  -- Les comptes anonymes d'abord : leurs réponses aux évènements effacés comptent encore
  delete from auth.users u
  where u.is_anonymous
    and coalesce(
      (select max(coalesce(e.ends_at, e.starts_at)) + interval '6 months'
       from public.rsvps r join public.events e on e.id = r.event_id
       where r.user_id = u.id),
      u.created_at + interval '30 days'
    ) < p_now;
  get diagnostics v_guests = row_count;

  delete from public.events
  where coalesce(ends_at, starts_at) < p_now - interval '24 months';
  get diagnostics v_events = row_count;

  delete from public.merge_tokens where expires_at < p_now;
  get diagnostics v_tokens = row_count;

  return jsonb_build_object('evenements', v_events, 'comptes_anonymes', v_guests, 'jetons', v_tokens);
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
revoke execute on function public.export_my_data() from public, anon;
revoke execute on function public.apply_retention(timestamptz) from public, anon, authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.export_my_data() to authenticated;
grant execute on function public.apply_retention(timestamptz) to service_role;

-- Chaque nuit à 3 h 17 (UTC)
create extension if not exists pg_cron;
select cron.schedule('tfek-conservation', '17 3 * * *', 'select public.apply_retention()');
