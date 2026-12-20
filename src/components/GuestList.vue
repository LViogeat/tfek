<template>
  <div class="guests">
    <!-- Organisateur : réponses hors de sa liste, à accepter ou refuser -->
    <div v-if="waiting.length" class="group">
      <h3 class="lbl group-title">À valider · {{ waiting.length }}</h3>
      <ul>
        <li v-for="r in waiting" :key="r.user_id">
          <span class="avatar mono pending">{{ initials(r.display_name) }}</span>
          <span class="name grow">
            {{ r.display_name }}<span v-if="r.plus_ones" class="muted"> +{{ r.plus_ones }}</span>
            <span class="muted small"> · {{ SHORT[r.status] }}</span>
          </span>
          <ion-button fill="clear" color="medium" size="small" :aria-label="`Refuser ${r.display_name}`" @click="emit('review', r, 'refused')">
            <ion-icon slot="icon-only" :icon="closeOutline" />
          </ion-button>
          <ion-button fill="outline" size="small" :aria-label="`Accepter ${r.display_name}`" @click="emit('review', r, 'approved')">
            <ion-icon slot="icon-only" :icon="checkmarkOutline" />
          </ion-button>
        </li>
      </ul>
    </div>
    <template v-for="group in groups" :key="group.status">
      <div v-if="group.guests.length" class="group">
        <h3 class="lbl group-title">{{ group.label }} · {{ group.total }}</h3>
        <ul>
          <li v-for="g in group.guests" :key="g.display_name + g.updated_at">
            <span class="avatar mono" :class="group.status">{{ initials(g.display_name) }}</span>
            <span class="name">
              {{ g.display_name }}<span v-if="g.is_me" class="muted"> (toi)</span>
              <span v-if="g.plus_ones" class="muted"> +{{ g.plus_ones }}</span>
              <span v-if="g.is_friend" class="lbl friend-tag">ami</span>
            </span>
          </li>
        </ul>
      </div>
    </template>
    <!-- Organisateur : prénoms de sa liste qui n'ont pas encore répondu, un même prénom regroupé (« × 2 ») -->
    <div v-if="pending?.length" class="group">
      <h3 class="lbl group-title">Pas encore répondu · {{ pending.length }}</h3>
      <ul>
        <li v-for="p in pendingByName" :key="p.key">
          <span class="avatar mono pending">{{ initials(p.name) }}</span>
          <span class="name grow">{{ p.name }}<span v-if="p.items.length > 1" class="muted mono"> × {{ p.items.length }}</span></span>
          <ion-button fill="clear" color="medium" size="small" :aria-label="`Un autre ${p.name}`" @click="emit('more', p.name)">
            <ion-icon slot="icon-only" :icon="addOutline" />
          </ion-button>
          <ion-button fill="clear" color="medium" size="small" :aria-label="`Retirer ${p.name}`" @click="emit('remove', p.items[p.items.length - 1]!)">
            <ion-icon slot="icon-only" :icon="removeOutline" />
          </ion-button>
        </li>
      </ul>
    </div>
    <!-- Organisateur : réponses refusées, qu'il peut encore accepter -->
    <div v-if="refused.length" class="group">
      <h3 class="lbl group-title">Non retenus · {{ refused.length }}</h3>
      <ul>
        <li v-for="r in refused" :key="r.user_id">
          <span class="avatar mono pending">{{ initials(r.display_name) }}</span>
          <span class="name grow muted">{{ r.display_name }}</span>
          <ion-button fill="clear" color="medium" size="small" :aria-label="`Accepter ${r.display_name}`" @click="emit('review', r, 'approved')">
            <ion-icon slot="icon-only" :icon="checkmarkOutline" />
          </ion-button>
        </li>
      </ul>
    </div>
    <p v-if="guests.length === 0 && !pending?.length && !reviewed?.length" class="muted empty">Personne n’a encore répondu.</p>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { IonButton, IonIcon } from '@ionic/vue'
import { addOutline, checkmarkOutline, closeOutline, removeOutline } from 'ionicons/icons'
import type { Guest, Invitee, ReviewedRsvp, RsvpStatus } from '@/lib/events'

const props = defineProps<{ guests: Guest[]; pending?: Invitee[]; reviewed?: ReviewedRsvp[] }>()
const emit = defineEmits<{
  remove: [invitee: Invitee]
  more: [name: string]
  review: [rsvp: ReviewedRsvp, approval: 'approved' | 'refused']
}>()

const LABELS: Record<RsvpStatus, string> = { going: 'Viennent', maybe: 'Peut-être', declined: 'Ne viennent pas' }
const SHORT: Record<RsvpStatus, string> = { going: 'oui', maybe: 'peut-être', declined: 'non' }

const waiting = computed(() => (props.reviewed ?? []).filter((r) => r.approval === 'pending'))
const refused = computed(() => (props.reviewed ?? []).filter((r) => r.approval === 'refused'))

const pendingByName = computed(() => {
  const byName = new Map<string, { key: string; name: string; items: Invitee[] }>()
  for (const i of props.pending ?? []) {
    const key = i.display_name.toLowerCase()
    const group = byName.get(key) ?? { key, name: i.display_name, items: [] }
    group.items.push(i)
    byName.set(key, group)
  }
  return [...byName.values()]
})

const groups = computed(() =>
  (['going', 'maybe', 'declined'] as RsvpStatus[]).map((status) => {
    const guests = props.guests.filter((g) => g.status === status)
    const total = status === 'declined' ? guests.length : guests.reduce((n, g) => n + 1 + g.plus_ones, 0)
    return { status, label: LABELS[status], guests, total }
  }),
)

function initials(name: string): string {
  return name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((p) => p[0]!.toUpperCase())
    .join('')
}
</script>

<style scoped>
.guests {
  padding: 0 16px;
}
.group + .group {
  margin-top: 20px;
}
.group-title {
  margin: 0 0 6px;
  color: var(--tfek-muted);
}
ul {
  list-style: none;
  margin: 0;
  padding: 0;
}
li {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 8px 0;
  border-bottom: 1px solid var(--tfek-line);
}
.avatar {
  width: 36px;
  height: 36px;
  border-radius: 9px;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 12px;
  font-weight: 700;
  background: var(--tfek-surface);
  color: var(--tfek-text);
  border: 1px solid var(--tfek-line);
}
.avatar.going {
  background: var(--t-accent);
  border-color: var(--t-accent);
  color: var(--t-on-accent);
}
.avatar.maybe {
  background: transparent;
  border-color: var(--t-accent);
  color: var(--t-accent);
}
.avatar.pending {
  background: transparent;
  border-style: dashed;
  color: var(--tfek-muted);
}
.name {
  font-size: 16px;
}
.friend-tag {
  margin-left: 8px;
  padding: 2px 6px;
  border: 1px solid var(--t-accent);
  border-radius: 5px;
  color: var(--t-accent);
  font-size: 10px;
  vertical-align: 2px;
}
.grow {
  flex: 1;
  min-width: 0;
}
.small {
  font-size: 0.85rem;
}
.empty {
  margin: 0;
}
</style>
