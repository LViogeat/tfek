<template>
  <ion-page :style="themeStyle(event?.theme)">
    <ion-header class="ion-no-border">
      <ion-toolbar>
        <ion-buttons slot="start">
          <ion-back-button default-href="/" text="" />
        </ion-buttons>
        <ion-buttons v-if="event" slot="end">
          <ion-button v-if="event.is_organizer" :router-link="`/e/${slug}/edit`" aria-label="Modifier">
            <ion-icon slot="icon-only" :icon="createOutline" />
          </ion-button>
          <ion-button aria-label="Partager" @click="shareInvitation">
            <ion-icon slot="icon-only" :icon="shareOutline" />
          </ion-button>
        </ion-buttons>
      </ion-toolbar>
    </ion-header>

    <ion-content>
      <ion-refresher slot="fixed" @ionRefresh="refresh($event)">
        <ion-refresher-content />
      </ion-refresher>

      <div v-if="loading && !event" class="center ion-padding">
        <ion-spinner name="crescent" />
      </div>

      <div v-else-if="!event" class="center ion-padding">
        <h2 class="disp">Évènement introuvable</h2>
        <ion-button router-link="/" fill="outline">Retour à l’accueil</ion-button>
      </div>

      <div v-else class="page-narrow">
        <!-- Juste après la création : on pousse l'organisateur à partager -->
        <div v-if="justCreated && event.is_organizer" class="created">
          <p class="disp created-title">Ton évènement est en ligne.</p>
          <ion-button expand="block" @click="shareInvitation">
            <ion-icon slot="start" :icon="shareOutline" />
            Inviter mes amis
          </ion-button>
        </div>

        <div class="ticket-wrap">
          <EventTicket :event="event" @calendar="addToCalendar" />
        </div>

        <template v-if="event.description">
          <h2 class="section-title">Le mot {{ ofName(event.organizer_name) }}</h2>
          <p class="description">{{ event.description }}</p>
        </template>

        <!-- Infos de l'organisateur : une seule liste, la plus récente en avant -->
        <section v-if="announcements.length || event.is_organizer" class="infos">
          <h2 class="section-title">Infos</h2>
          <div v-if="event.is_organizer" class="compose">
            <ion-textarea
              v-model="newAnnouncement"
              class="compose-input"
              placeholder="Nouvelle info pour les invités"
              aria-label="Nouvelle info"
              :auto-grow="true"
              :rows="1"
              :maxlength="2000"
            />
            <ion-button
              class="compose-send"
              shape="round"
              aria-label="Publier et partager"
              :disabled="!newAnnouncement.trim() || posting"
              @click="publishAnnouncement"
            >
              <ion-icon slot="icon-only" :icon="megaphoneOutline" />
            </ion-button>
          </div>
          <ul class="info-list">
            <li v-for="(a, i) in announcements" :key="a.id" class="info" :class="{ latest: i === 0 }">
              <div class="info-head lbl">
                <span v-if="KIND_LABELS[a.kind]" class="info-kind">{{ KIND_LABELS[a.kind] }} ·</span>
                <span class="muted">{{ formatRelative(a.created_at) }}</span>
                <span v-if="event.is_organizer" class="info-actions">
                  <button type="button" aria-label="Partager l’info" @click="shareAnnouncement(a.body)">
                    <ion-icon :icon="shareOutline" aria-hidden="true" />
                  </button>
                  <button type="button" aria-label="Supprimer l’info" @click="removeAnnouncement(a.id)">
                    <ion-icon :icon="trashOutline" aria-hidden="true" />
                  </button>
                </span>
              </div>
              <dl v-if="a.kind === 'change'" class="change">
                <template v-for="(row, j) in parseChange(a.body)" :key="j">
                  <dt v-if="row.label" class="lbl muted">{{ row.label }}</dt>
                  <dd :class="{ wide: !row.label }">
                    <span class="change-new">{{ row.value }}</span>
                    <s v-if="row.before" class="change-old">{{ row.before }}</s>
                  </dd>
                </template>
              </dl>
              <p v-else class="info-body">{{ a.body }}</p>
            </li>
          </ul>
        </section>

        <h2 class="section-title">Qui vient</h2>
        <p v-if="event.counts && !event.show_guest_list && !event.is_organizer" class="counts mono">
          <strong>{{ event.counts.going }} oui</strong>
          <span v-if="event.counts.maybe" class="muted"> · {{ event.counts.maybe }} peut-être</span>
        </p>
        <template v-if="event.show_guest_list || event.is_organizer">
          <p v-if="event.is_organizer && !event.show_guest_list" class="muted small pad">
            {{ event.show_counts ? 'Liste visible par toi seul' : 'Réponses visibles par toi seul' }}
          </p>
          <GuestList
            :guests="guests"
            :pending="event.is_organizer ? pending : []"
            :reviewed="event.is_organizer ? reviewed : []"
            @remove="removeInvitee"
            @more="addOneMore"
            @review="review"
          />
        </template>
        <p v-else-if="event.counts" class="muted pad">Liste des invités privée</p>
        <p v-else class="muted pad">Réponses privées</p>

        <div v-if="event.is_organizer && !event.cancelled_at" class="ion-padding">
          <!-- Amis tfek : invités d'un appui, l'évènement apparaît dans leurs invitations -->
          <div v-if="invitableFriends.length" class="friend-chips" role="group" aria-label="Inviter des amis">
            <button
              v-for="f in invitableFriends"
              :key="f.user_id"
              type="button"
              class="friend-chip"
              :disabled="adding"
              @click="inviteFriend(f)"
            >
              <ion-icon :icon="addOutline" aria-hidden="true" />
              {{ f.display_name }}
            </button>
          </div>
          <div class="add-invitees">
            <ion-input
              v-model="newInvitees"
              class="add-input"
              placeholder="Ajouter des invités"
              :maxlength="2000"
              autocapitalize="words"
              @keyup.enter="addNames"
            />
            <ion-button :disabled="!newInvitees.trim() || adding" @click="addNames">
              <ion-icon slot="icon-only" :icon="personAddOutline" />
            </ion-button>
          </div>
          <ion-button expand="block" fill="outline" color="dark" @click="shareReminder">
            <ion-icon slot="start" :icon="notificationsOutline" />
            Relancer
          </ion-button>
        </div>

        <div class="footer muted">
          <router-link to="/new">Crée ton évènement avec tfek</router-link>
        </div>
      </div>
    </ion-content>

    <ion-footer v-if="event && !event.cancelled_at && !event.is_organizer" class="ion-no-border">
      <RsvpBar
        :slug="slug"
        :my-rsvp="event.my_rsvp"
        :allow-plus-ones="event.allow_plus_ones"
        :invitees="invitees"
        @answered="onAnswered"
      >
        <div v-if="showAccountNudge" class="nudge">
          <p><strong>C’est noté.</strong></p>
          <div class="nudge-actions">
            <ion-button size="small" :router-link="`/login?redirect=/e/${slug}`">Créer mon compte</ion-button>
            <ion-button size="small" fill="clear" color="medium" @click="nudgeDismissed = true">Plus tard</ion-button>
          </div>
        </div>
      </RsvpBar>
    </ion-footer>
  </ion-page>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import {
  IonPage, IonHeader, IonToolbar, IonContent, IonFooter, IonButtons, IonBackButton, IonButton, IonIcon,
  IonTextarea, IonSpinner, IonInput,
  IonRefresher, IonRefresherContent, actionSheetController, alertController, toastController, onIonViewWillEnter,
} from '@ionic/vue'
import {
  megaphoneOutline, shareOutline, createOutline, trashOutline, notificationsOutline, personAddOutline, addOutline,
} from 'ionicons/icons'
import EventTicket from '@/components/EventTicket.vue'
import RsvpBar from '@/components/RsvpBar.vue'
import GuestList from '@/components/GuestList.vue'
import { currentUser, isRegistered, mergedVersion } from '@/lib/auth'
import {
  addInvitees, deleteAnnouncement, deleteInvitee, getAnnouncements, getEvent, getGuests, getInvitees, getReviewedRsvps,
  postAnnouncement, setRsvpApproval, type Announcement, type AnnouncementKind, type EventDetails, type Guest, type Invitee,
  type ReviewedRsvp, type RsvpStatus,
} from '@/lib/events'
import { formatRelative, ofName, parseChange, parseNames } from '@/lib/format'
import { getInvitableFriends, inviteFriends } from '@/lib/friends'
import { themeStyle } from '@/lib/themes'
import { announcementText, eventUrl, invitationText, maybeText, reminderText, shareUrl } from '@/lib/share'
import { takePendingShare } from '@/lib/pendingShare'
import { openShareSheet } from '@/lib/shareSheet'
import { downloadIcs } from '@/lib/ics'

const props = defineProps<{ slug: string }>()
const route = useRoute()

const event = ref<EventDetails | null>(null)
const guests = ref<Guest[]>([])
const announcements = ref<Announcement[]>([])
const invitees = ref<Invitee[]>([])
const newInvitees = ref('')
const adding = ref(false)
const invitableFriends = ref<{ user_id: string; display_name: string }[]>([])
// Organisateur : réponses à valider et réponses refusées
const reviewed = ref<ReviewedRsvp[]>([])
// Organisateur : prénoms de sa liste sans réponse
const pending = computed(() => invitees.value.filter((i) => i.status === null))
const KIND_LABELS: Record<AnnouncementKind, string> = { message: '', change: 'Changement', cancel: 'Annulation' }
const loading = ref(true)
const newAnnouncement = ref('')
const posting = ref(false)
const justAnswered = ref(false)
const nudgeDismissed = ref(false)

const justCreated = computed(() => route.query.created === '1')
const url = computed(() => eventUrl(props.slug))
// Lien des messages partagés : change avec les réponses pour que WhatsApp refasse l'aperçu
const sharedUrl = computed(() => (event.value ? shareUrl(event.value, guests.value) : url.value))
const showAccountNudge = computed(() => justAnswered.value && !isRegistered.value && !nudgeDismissed.value)

// Plusieurs déclencheurs (entrée sur la page, réponse, changement de session, fusion) :
// seule la réponse de la dernière requête est appliquée.
let loadSeq = 0

async function load() {
  const seq = ++loadSeq
  loading.value = true
  try {
    const e = await getEvent(props.slug)
    const [g, a, i, f, r] = e
      ? await Promise.all([
          e.show_guest_list || e.is_organizer ? getGuests(props.slug) : Promise.resolve([]),
          getAnnouncements(props.slug),
          getInvitees(props.slug),
          e.is_organizer ? getInvitableFriends(props.slug) : Promise.resolve([]),
          e.is_organizer ? getReviewedRsvps(e.id) : Promise.resolve([]),
        ])
      : [[], [], [], [], []]
    if (seq !== loadSeq) return
    event.value = e
    guests.value = g
    announcements.value = a
    invitees.value = i
    invitableFriends.value = f
    reviewed.value = r
    // Retour du formulaire après un changement d'heure, de lieu ou une annulation : on fait partager l'info
    const toShare = e?.is_organizer ? takePendingShare(props.slug) : null
    if (toShare) shareAnnouncement(toShare)
  } catch (err) {
    if (seq === loadSeq) await toast((err as Error).message, 'danger')
  } finally {
    if (seq === loadSeq) loading.value = false
  }
}

async function refresh(ev: CustomEvent) {
  await load()
  ;(ev.target as HTMLIonRefresherElement).complete()
}

async function toast(message: string, color = 'dark') {
  const t = await toastController.create({ message, duration: 2500, color, position: 'top' })
  await t.present()
}

async function onAnswered(status: RsvpStatus) {
  justAnswered.value = true
  await load()
  if (event.value?.my_rsvp?.approval === 'pending') await toast('Réponse envoyée à l’organisateur.')
  else await toast(status === 'declined' ? 'Réponse envoyée. Merci.' : 'Réponse enregistrée.')
}

function shareInvitation() {
  if (!event.value) return
  void openShareSheet({
    header: 'Inviter des amis',
    title: event.value.title,
    text: invitationText(event.value.title, sharedUrl.value),
    url: sharedUrl.value,
  })
}

function shareAnnouncement(body: string) {
  if (!event.value) return
  void openShareSheet({
    header: 'Prévenir les invités',
    title: event.value.title,
    text: announcementText(event.value.title, body, sharedUrl.value),
    url: sharedUrl.value,
  })
}

/**
 * Relancer : ceux qui n'ont pas répondu et/ou ceux qui ont dit « peut-être ».
 * Réponses privées : pas de prénoms dans le groupe, ils révéleraient qui a répondu quoi.
 */
async function shareReminder() {
  const e = event.value
  if (!e) return
  const named = (names: string[]) => (e.show_guest_list ? names : [])
  const pendingNames = pending.value.map((i) => i.display_name)
  const maybeNames = guests.value.filter((g) => g.status === 'maybe').map((g) => g.display_name)

  const share = (text: string) =>
    openShareSheet({ header: 'Relancer les invités', title: e.title, text, url: sharedUrl.value })
  // Toujours un choix pour ceux qui n'ont pas répondu : nominatif si des invités attendus n'ont pas
  // répondu, sinon général (le groupe compte souvent plus de monde que la liste)
  const options: { text: string; share: () => Promise<void> }[] = [
    pendingNames.length
      ? {
          text: `Pas encore répondu · ${pendingNames.length}`,
          share: () => share(reminderText(e.title, sharedUrl.value, named(pendingNames))),
        }
      : { text: 'Ceux qui n’ont pas répondu', share: () => share(reminderText(e.title, sharedUrl.value)) },
  ]
  if (maybeNames.length) {
    options.push({
      text: `Peut-être · ${maybeNames.length}`,
      share: () => share(maybeText(e.title, sharedUrl.value, named(maybeNames))),
    })
  }
  if (options.length === 1) {
    await options[0]!.share()
    return
  }
  const sheet = await actionSheetController.create({
    header: 'Relancer',
    buttons: [
      ...options.map((o) => ({
        text: o.text,
        // Les erreurs dans les handlers sont avalées par Ionic : on les affiche
        handler: () => {
          o.share().catch((err) => void toast((err as Error).message, 'danger'))
        },
      })),
      { text: 'Annuler', role: 'cancel' },
    ],
  })
  await sheet.present()
}

async function publishAnnouncement() {
  if (!event.value || !newAnnouncement.value.trim()) return
  posting.value = true
  const body = newAnnouncement.value.trim()
  try {
    await postAnnouncement(event.value.id, body)
    newAnnouncement.value = ''
    announcements.value = await getAnnouncements(props.slug)
    shareAnnouncement(body)
  } catch (err) {
    await toast((err as Error).message, 'danger')
  } finally {
    posting.value = false
  }
}

async function addNames() {
  const names = parseNames(newInvitees.value)
  if (!names.length || adding.value) return
  adding.value = true
  try {
    const added = await addInvitees(props.slug, names)
    newInvitees.value = ''
    invitees.value = await getInvitees(props.slug)
    if (added === 0 && names.length === 1) await alreadyListed(names[0]!)
    else if (added < names.length) await toast(added ? `${added} ajouté${added > 1 ? 's' : ''}, les autres étaient déjà là` : 'Déjà dans la liste')
  } catch (err) {
    await toast((err as Error).message, 'danger')
  } finally {
    adding.value = false
  }
}

/** Prénom déjà dans la liste : proposer d'en ajouter un autre (deux Alex). */
async function alreadyListed(name: string) {
  const t = await toastController.create({
    message: `${name} est déjà dans la liste`,
    duration: 4000,
    color: 'dark',
    position: 'top',
    buttons: [{ text: 'Un autre', handler: () => void addOneMore(name) }],
  })
  await t.present()
}

/** Un prénom de plus, identique (« Alex × 2 ») : la liste est complétée jusqu'au nombre voulu. */
async function addOneMore(name: string) {
  if (adding.value) return
  adding.value = true
  try {
    const count = invitees.value.filter((i) => i.display_name.toLowerCase() === name.toLowerCase()).length
    await addInvitees(props.slug, Array<string>(count + 1).fill(name))
    invitees.value = await getInvitees(props.slug)
  } catch (err) {
    await toast((err as Error).message, 'danger')
  } finally {
    adding.value = false
  }
}

async function review(r: ReviewedRsvp, approval: 'approved' | 'refused') {
  try {
    await setRsvpApproval(props.slug, r.user_id, approval)
    await load()
  } catch (err) {
    await toast((err as Error).message, 'danger')
  }
}

async function inviteFriend(friend: { user_id: string; display_name: string }) {
  if (adding.value) return
  adding.value = true
  try {
    await inviteFriends(props.slug, [friend.user_id])
    ;[invitees.value, invitableFriends.value] = await Promise.all([getInvitees(props.slug), getInvitableFriends(props.slug)])
  } catch (err) {
    await toast((err as Error).message, 'danger')
  } finally {
    adding.value = false
  }
}

async function removeInvitee(invitee: Invitee) {
  try {
    await deleteInvitee(invitee.id)
    invitees.value = invitees.value.filter((i) => i.id !== invitee.id)
  } catch (err) {
    await toast(`${invitee.display_name} n’a pas pu être retiré : ${(err as Error).message}`, 'danger')
  }
}

async function removeAnnouncement(id: string) {
  const alert = await alertController.create({
    header: 'Supprimer cette info ?',
    buttons: [
      { text: 'Annuler', role: 'cancel' },
      {
        text: 'Supprimer',
        role: 'destructive',
        handler: async () => {
          try {
            await deleteAnnouncement(id)
            announcements.value = announcements.value.filter((a) => a.id !== id)
          } catch (err) {
            await toast(`L’info n’a pas pu être supprimée : ${(err as Error).message}`, 'danger')
          }
        },
      },
    ],
  })
  await alert.present()
}

async function addToCalendar() {
  if (!event.value) return
  try {
    await downloadIcs({ ...event.value, url: url.value })
  } catch (err) {
    // Partage annulé par l'utilisateur en natif : rien à signaler
    if (!/cancel/i.test((err as Error).message)) await toast((err as Error).message, 'danger')
  }
}

onIonViewWillEnter(load)
// Recharge quand la session change (connexion, fusion de compte…)
watch([() => currentUser.value?.id, mergedVersion], () => void load())
</script>

<style scoped>
.center {
  text-align: center;
  margin-top: 48px;
}
.ticket-wrap {
  padding: 4px 16px 0;
}
.created {
  margin: 4px 16px 16px;
  padding: 16px;
  border-radius: 14px;
  background: var(--tfek-surface);
}
.created-title {
  font-size: 1.35rem;
  margin: 0 0 6px;
}
.created p {
  margin: 0 0 12px;
  line-height: 1.45;
}
.nudge {
  margin-bottom: 12px;
  padding-bottom: 12px;
  border-bottom: 1px solid var(--tfek-line);
}
.nudge p {
  margin: 0 0 6px;
  line-height: 1.45;
  font-size: 14px;
}
.nudge-actions {
  display: flex;
  gap: 4px;
}
.description {
  white-space: pre-wrap;
  line-height: 1.55;
  margin: 0 16px;
  font-size: 16px;
}
.compose {
  display: flex;
  align-items: flex-end;
  gap: 8px;
  margin: 0 16px 8px;
  padding: 4px 6px 4px 14px;
  border-radius: 14px;
  background: var(--tfek-surface);
}
.compose-input {
  flex: 1;
  --padding-top: 10px;
  --padding-bottom: 10px;
}
.compose-send {
  margin: 0 0 4px;
  --padding-start: 12px;
  --padding-end: 12px;
}
.info-list {
  list-style: none;
  margin: 0 16px;
  padding: 0;
}
.info {
  padding: 12px 0;
  border-bottom: 1px solid var(--tfek-line);
}
.info:last-child {
  border-bottom: 0;
}
/* La plus récente, encadrée comme une note posée sur le billet */
.info.latest {
  padding: 12px 14px;
  border: 1px solid color-mix(in srgb, var(--t-accent) 45%, transparent);
  border-radius: 14px;
}
.info-head {
  display: flex;
  align-items: center;
  gap: 6px;
  min-height: 28px;
}
.info-kind {
  color: var(--t-accent);
}
.info-actions {
  display: flex;
  gap: 2px;
  margin-left: auto;
}
.info-actions button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 36px;
  height: 36px;
  border: 0;
  border-radius: 50%;
  background: transparent;
  color: var(--tfek-muted);
  font-size: 18px;
  cursor: pointer;
}
.change {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr);
  column-gap: 16px;
  row-gap: 10px;
  align-items: baseline;
  margin: 8px 0 0;
}
.change dt {
  margin: 0;
}
.change dd {
  margin: 0;
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  column-gap: 10px;
  row-gap: 2px;
}
.change dd.wide {
  grid-column: span 2;
}
.change-new {
  font-size: 16px;
  font-weight: 700;
  line-height: 1.35;
}
.change-old {
  color: var(--tfek-muted);
  font-size: 14px;
  line-height: 1.35;
}
.info-body {
  margin: 4px 0 0;
  white-space: pre-wrap;
  line-height: 1.45;
  font-size: 16px;
}
.counts {
  margin: -4px 16px 14px;
  font-size: 15px;
}
.friend-chips {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 12px;
}
.friend-chip {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  min-height: 36px;
  padding: 0 12px 0 8px;
  border-radius: 999px;
  border: 1px solid var(--t-accent);
  background: transparent;
  color: var(--t-accent);
  font: 600 14px/1 var(--ion-font-family);
  cursor: pointer;
}
.friend-chip:disabled {
  opacity: 0.5;
}
.add-invitees {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 12px;
  padding: 0 4px 0 14px;
  border-radius: 12px;
  background: var(--tfek-surface);
}
.add-input {
  flex: 1;
}
.pad {
  margin: 0 16px 12px;
}
.small {
  font-size: 0.85rem;
}
.footer {
  text-align: center;
  font-size: 0.85rem;
  padding: 32px 16px 48px;
}
.footer a {
  color: var(--tfek-muted);
}
</style>
