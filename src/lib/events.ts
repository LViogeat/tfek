import { supabase } from './supabase'
import type { Database } from './database.types'
import type { ThemeId } from './themes'

export type RsvpStatus = Database['public']['Enums']['rsvp_status']
/** `pending` : l'organisateur valide les réponses hors de sa liste ; `refused` : réponse non retenue. */
export type RsvpApproval = Database['public']['Enums']['rsvp_approval']
export type EventVisibility = Database['public']['Enums']['event_visibility']
export type EventRow = Database['public']['Tables']['events']['Row']

export interface EventDetails {
  id: string
  slug: string
  title: string
  description: string | null
  starts_at: string
  ends_at: string | null
  location: string | null
  cover_url: string | null
  theme: string
  visibility: EventVisibility
  show_guest_list: boolean
  show_counts: boolean
  allow_plus_ones: boolean
  /** Prénoms de la liste acceptés d'office, les autres réponses attendent l'organisateur */
  require_approval: boolean
  cancelled_at: string | null
  created_at: string
  organizer_name: string
  is_organizer: boolean
  /** `null` quand l'organisateur garde les réponses pour lui */
  counts: { going: number; maybe: number; declined: number } | null
  my_rsvp: {
    status: RsvpStatus
    display_name: string
    plus_ones: number
    approval: RsvpApproval
    invitee_id: string | null
  } | null
}

/**
 * Invité attendu (prénom ajouté par l'organisateur). Un invité ne reçoit que les prénoms libres et le
 * sien ; l'organisateur les reçoit tous, avec leur réponse (`null` : pas encore répondu).
 */
export interface Invitee {
  id: string
  display_name: string
  is_me: boolean
  status: RsvpStatus | null
}

export interface Guest {
  display_name: string
  status: RsvpStatus
  plus_ones: number
  is_me: boolean
  /** Un de mes amis (compte tfek) */
  is_friend: boolean
  updated_at: string
}

/** `change` : heure, date ou lieu modifiés ; `cancel` : évènement annulé. */
export type AnnouncementKind = 'message' | 'change' | 'cancel'

export interface Announcement {
  id: string
  body: string
  kind: AnnouncementKind
  created_at: string
}

export interface EventInput {
  title: string
  description: string | null
  starts_at: string
  ends_at: string | null
  location: string | null
  visibility: EventVisibility
  show_guest_list: boolean
  show_counts: boolean
  allow_plus_ones: boolean
  require_approval: boolean
  theme: ThemeId
}

/** Réponse en attente ou refusée (organisateur : lue directement dans `rsvps`). */
export interface ReviewedRsvp {
  user_id: string
  display_name: string
  status: RsvpStatus
  plus_ones: number
  approval: RsvpApproval
}

/** Lève une erreur Supabase ; sans erreur, `data` est présent (sauf maybeSingle / RPC nullable). */
function check<T>(res: { data: T | null; error: { message: string } | null }): T {
  if (res.error) throw new Error(res.error.message)
  return res.data as T
}

export async function getEvent(slug: string): Promise<EventDetails | null> {
  const data = check(await supabase.rpc('get_event', { p_slug: slug }))
  return (data as unknown as EventDetails | null) ?? null
}

export async function getGuests(slug: string): Promise<Guest[]> {
  return check(await supabase.rpc('get_event_guests', { p_slug: slug }))
}

export async function getAnnouncements(slug: string): Promise<Announcement[]> {
  return check(await supabase.rpc('get_event_announcements', { p_slug: slug })) as Announcement[]
}

/** `inviteeId` : prénom de la liste choisi par l'invité (« c'est moi »). */
export async function respond(
  slug: string,
  status: RsvpStatus,
  displayName: string,
  plusOnes = 0,
  inviteeId: string | null = null,
) {
  check(
    await supabase.rpc('rsvp', {
      p_slug: slug,
      p_status: status,
      p_display_name: displayName,
      p_plus_ones: plusOnes,
      ...(inviteeId ? { p_invitee_id: inviteeId } : {}),
    }),
  )
}

export async function getInvitees(slug: string): Promise<Invitee[]> {
  return check(await supabase.rpc('get_event_invitees', { p_slug: slug })) as Invitee[]
}

/**
 * Renvoie le nombre de prénoms ajoutés. Un prénom déjà dans la liste n'est pas repris ; répété N fois,
 * il compte N personnes (la liste est complétée jusqu'à N).
 */
export async function addInvitees(slug: string, names: string[]): Promise<number> {
  return check(await supabase.rpc('add_invitees', { p_slug: slug, p_names: names }))
}

/** Organisateur : réponses qui attendent sa décision, et celles qu'il a refusées. */
export async function getReviewedRsvps(eventId: string): Promise<ReviewedRsvp[]> {
  return check(
    await supabase
      .from('rsvps')
      .select('user_id, display_name, status, plus_ones, approval')
      .eq('event_id', eventId)
      .neq('approval', 'approved')
      .order('created_at'),
  )
}

export async function setRsvpApproval(slug: string, userId: string, approval: 'approved' | 'refused') {
  check(await supabase.rpc('set_rsvp_approval', { p_slug: slug, p_user_id: userId, p_approval: approval }))
}

export async function deleteInvitee(id: string) {
  check(await supabase.from('invitees').delete().eq('id', id))
}

/**
 * Crée l'évènement. Avec `draftId`, la publication d'un brouillon est idempotente : si un autre
 * onglet l'a déjà publié (contrainte unique organisateur + brouillon), on renvoie celui-là.
 */
export async function createEvent(input: EventInput, draftId?: string): Promise<EventRow> {
  const res = await supabase.from('events').insert({ ...input, draft_id: draftId ?? null }).select().single()
  if (res.error?.code === '23505' && draftId) {
    return check(await supabase.from('events').select().eq('draft_id', draftId).single())
  }
  return check(res)
}

export async function updateEvent(id: string, input: Partial<EventInput> & { cancelled_at?: string | null }) {
  return check(await supabase.from('events').update(input).eq('id', id).select().single())
}

/** Event à modifier, uniquement si l'utilisateur en est l'organisateur. */
export async function getEventForEdit(slug: string, userId: string): Promise<EventRow | null> {
  return (
    check(await supabase.from('events').select().eq('slug', slug).eq('organizer_id', userId).maybeSingle()) ?? null
  )
}

export async function postAnnouncement(eventId: string, body: string, kind: AnnouncementKind = 'message') {
  check(await supabase.from('announcements').insert({ event_id: eventId, body, kind }))
}

/** Dupliquer : reprend la liste des invités attendus de `from` dans `to`. */
export async function copyInvitees(from: string, to: string): Promise<number> {
  return check(await supabase.rpc('copy_invitees', { p_from: from, p_to: to }))
}

export async function deleteAnnouncement(id: string) {
  check(await supabase.from('announcements').delete().eq('id', id))
}

export async function listOrganized(userId: string): Promise<EventRow[]> {
  return check(
    await supabase.from('events').select().eq('organizer_id', userId).order('starts_at', { ascending: true }),
  )
}

export interface Invitation {
  /** `null` : invité par un ami organisateur, pas encore répondu */
  status: RsvpStatus | null
  approval: RsvpApproval | null
  event: EventRow
}

/** Évènements auxquels j'ai répondu, et ceux où un organisateur m'a invité comme ami. */
export async function listInvitations(userId: string): Promise<Invitation[]> {
  const [answered, invited] = await Promise.all([
    supabase.from('rsvps').select('status, approval, events(*)').eq('user_id', userId).then(check),
    supabase.from('invitees').select('events(*)').eq('user_id', userId).then(check),
  ])
  const byEvent = new Map<string, Invitation>()
  for (const r of invited) if (r.events) byEvent.set(r.events.id, { status: null, approval: null, event: r.events as EventRow })
  for (const r of answered) if (r.events) byEvent.set(r.events.id, { status: r.status, approval: r.approval, event: r.events as EventRow })
  return [...byEvent.values()]
    .filter((i) => i.event.organizer_id !== userId)
    .sort((a, b) => a.event.starts_at.localeCompare(b.event.starts_at))
}

export async function getMyDisplayName(userId: string): Promise<string | null> {
  const { data, error } = await supabase.from('profiles').select('display_name').eq('id', userId).maybeSingle()
  if (error) throw new Error(error.message)
  return data?.display_name ?? null
}

export async function setMyDisplayName(userId: string, name: string) {
  check(await supabase.from('profiles').update({ display_name: name }).eq('id', userId))
}
