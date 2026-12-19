<template>
  <div class="editor">
    <!-- Couleur du billet : une pastille par thème -->
    <div class="swatches" role="radiogroup" aria-label="Couleur du billet">
      <button
        v-for="t in THEMES"
        :key="t.id"
        type="button"
        role="radio"
        class="swatch"
        :class="{ selected: theme === t.id }"
        :aria-checked="theme === t.id"
        :aria-label="t.label"
        :title="t.label"
        :style="{ background: t.band, color: t.stamp }"
        @click="theme = t.id"
      >
        <span class="swatch-ring" />
      </button>
    </div>

    <article class="ticket">
      <header class="band">
        <div class="frame" aria-hidden="true"></div>
        <TfekStamp class="logo" />
        <div class="lbl number">N° {{ number }}</div>
        <textarea
          ref="titleEl"
          v-model="title"
          class="disp title editable"
          placeholder="Nom de l’évènement"
          aria-label="Titre"
          rows="1"
          maxlength="120"
          enterkeyhint="next"
          required
          @input="fitTitle"
          @keydown.enter.prevent="focusNext"
        />
      </header>

      <div class="fields">
        <label class="field">
          <span class="lbl key">Date</span>
          <span class="picker editable">
            <span class="mono value">{{ dateLabel }}</span>
            <input :value="startDate" type="date" aria-label="Date" @change="setDate" @click="openPicker" />
          </span>
        </label>
        <div class="field">
          <label>
            <span class="lbl key">Heure</span>
            <span class="picker editable">
              <span class="mono value">{{ startTime || '--:--' }}</span>
              <input :value="startTime" type="time" aria-label="Heure" @change="setTime" @click="openPicker" />
            </span>
          </label>
          <button v-if="!showEnd" type="button" class="lbl add-end" @click="addEnd">+ Fin</button>
        </div>

        <div v-if="showEnd" class="field wide">
          <span class="lbl key">Fin</span>
          <div class="end-row">
            <label class="picker editable">
              <span class="mono value">{{ endLabel }}</span>
              <input :value="endsAt" type="datetime-local" aria-label="Fin" :min="startsAt" @change="setEnd" @click="openPicker" />
            </label>
            <button type="button" class="remove-end" aria-label="Retirer la fin" @click="removeEnd">
              <ion-icon :icon="closeOutline" aria-hidden="true" />
            </button>
          </div>
        </div>

        <label class="field wide">
          <span class="lbl key">Lieu</span>
          <input
            ref="locationEl"
            v-model="location"
            class="value text editable"
            placeholder="Adresse ou nom du lieu"
            aria-label="Lieu"
            maxlength="300"
            enterkeyhint="next"
          />
        </label>
      </div>

      <div class="perforation" aria-hidden="true"></div>

      <!-- Rappel des actions de la page de l'évènement, inactives ici -->
      <div class="actions" aria-hidden="true">
        <span class="action">
          <ion-icon :icon="calendarOutline" />
          Ajouter à l’agenda
        </span>
        <span v-if="location.trim()" class="action">
          <ion-icon :icon="mapOutline" />
          Voir la carte
        </span>
      </div>
    </article>

    <h2 class="section-title">Le mot de l’organisateur</h2>
    <textarea
      ref="descriptionEl"
      v-model="description"
      class="description editable"
      placeholder="Programme, quoi ramener, infos pratiques…"
      aria-label="Description"
      rows="3"
      maxlength="5000"
      @input="fitDescription"
    />
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { IonIcon } from '@ionic/vue'
import { calendarOutline, closeOutline, mapOutline } from 'ionicons/icons'
import TfekStamp from './TfekStamp.vue'
import { THEMES, type ThemeId } from '@/lib/themes'
import { ticketDate } from '@/lib/format'

// Le billet de la page de l'évènement, mais chaque zone se remplit directement
const props = defineProps<{ slug?: string }>()
const title = defineModel<string>('title', { required: true })
const location = defineModel<string>('location', { required: true })
const description = defineModel<string>('description', { required: true })
const theme = defineModel<ThemeId>('theme', { required: true })
/** Début et fin au format `datetime-local` (« 2026-12-31T20:00 »), fin vide si aucune */
const startsAt = defineModel<string>('startsAt', { required: true })
const endsAt = defineModel<string>('endsAt', { required: true })
const showEnd = defineModel<boolean>('showEnd', { required: true })

const titleEl = ref<HTMLTextAreaElement>()
const locationEl = ref<HTMLInputElement>()
const descriptionEl = ref<HTMLTextAreaElement>()

// Numéro du billet : connu seulement une fois publié
const number = computed(() => (props.slug ? props.slug.toUpperCase() : '··········'))

const startDate = computed(() => startsAt.value.slice(0, 10))
const startTime = computed(() => startsAt.value.slice(11, 16))

function toLocalValue(d: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`
}

/** Nouveau début choisi : la fin, s'il y en a une, suit (même durée). */
function moveStart(next: string) {
  const before = localDate(startsAt.value)
  const after = localDate(next)
  const end = localDate(endsAt.value)
  startsAt.value = next
  if (before && after && end) endsAt.value = toLocalValue(new Date(end.getTime() + after.getTime() - before.getTime()))
}

// Un champ natif vidé (bouton « Réinitialiser » d'iOS, touche Suppr) reprend sa valeur : le billet n'a pas de date vide
function setDate(e: Event) {
  const input = e.target as HTMLInputElement
  if (!input.value) input.value = startDate.value
  else moveStart(`${input.value}T${startTime.value || '20:00'}`)
}
function setTime(e: Event) {
  const input = e.target as HTMLInputElement
  if (!input.value) input.value = startTime.value
  else moveStart(`${startDate.value}T${input.value}`)
}
function setEnd(e: Event) {
  const input = e.target as HTMLInputElement
  if (!input.value) input.value = endsAt.value
  else endsAt.value = input.value
}

function localDate(value: string): Date | null {
  const d = new Date(value)
  return Number.isNaN(d.getTime()) ? null : d
}

const dateLabel = computed(() => {
  const d = localDate(startsAt.value)
  return d ? ticketDate(d.toISOString()) : '---'
})
const endLabel = computed(() => {
  const d = localDate(endsAt.value)
  if (!d) return '--:--'
  const time = endsAt.value.slice(11, 16)
  return endsAt.value.slice(0, 10) === startDate.value ? time : `${ticketDate(d.toISOString())} ${time}`
})

/** Ouvre le sélecteur natif au clic, aussi sur ordinateur (où seul l'icône l'ouvre). */
function openPicker(e: Event) {
  const input = e.target as HTMLInputElement
  try {
    input.showPicker?.()
  } catch {
    // Navigateur sans showPicker ou appel refusé : le champ reste utilisable au clavier
  }
}

function addEnd() {
  // Proposée trois heures après le début, le même jour si possible
  const start = localDate(startsAt.value)
  if (start) endsAt.value = toLocalValue(new Date(start.getTime() + 3 * 3600e3))
  showEnd.value = true
}

function removeEnd() {
  endsAt.value = ''
  showEnd.value = false
}

function focusNext() {
  locationEl.value?.focus()
}

/** Les zones de texte s'agrandissent avec leur contenu, comme le texte du billet. */
function fit(el?: HTMLTextAreaElement) {
  // Page encore cachée par Ionic (hauteur nulle) : on garde la hauteur minimale du CSS
  if (!el || !el.offsetParent) return
  el.style.height = 'auto'
  el.style.height = `${el.scrollHeight}px`
}
function fitTitle(e: Event) {
  // Pas de retour à la ligne dans un titre (collé depuis un message par exemple). On lit le champ
  // lui-même : le modèle n'est mis à jour qu'au rendu suivant du parent
  const el = e.target as HTMLTextAreaElement
  if (el.value.includes('\n')) {
    const at = el.selectionStart
    const cleaned = el.value.replace(/\s*\n\s*/g, ' ')
    el.value = cleaned
    el.setSelectionRange(Math.min(at, cleaned.length), Math.min(at, cleaned.length))
    title.value = cleaned
  }
  fit(el)
}
function fitDescription() {
  fit(descriptionEl.value)
}

// Contenu rempli depuis un brouillon ou un évènement : on réajuste les hauteurs
watch([title, description], () => nextTick(refit))
function refit() {
  fit(titleEl.value)
  fit(descriptionEl.value)
}
// Page affichée (Ionic la garde cachée en cache) ou largeur changée : on réajuste aussi
let observer: ResizeObserver | null = null
let lastWidth = 0
onMounted(() => {
  refit()
  observer = new ResizeObserver(([entry]) => {
    const width = entry?.contentRect.width ?? 0
    if (width && width !== lastWidth) {
      lastWidth = width
      refit()
    }
  })
  if (titleEl.value) observer.observe(titleEl.value)
})
onBeforeUnmount(() => observer?.disconnect())
</script>

<style scoped>
.swatches {
  display: flex;
  justify-content: center;
  gap: 12px;
  padding: 4px 0 16px;
}
.swatch {
  position: relative;
  width: 34px;
  height: 34px;
  padding: 0;
  border-radius: 50%;
  border: 1px solid color-mix(in srgb, currentColor 55%, transparent);
  cursor: pointer;
  transition: transform 0.15s ease;
}
.swatch-ring {
  position: absolute;
  inset: -6px;
  border-radius: 50%;
  border: 2px solid transparent;
}
.swatch.selected {
  transform: scale(1.08);
}
.swatch.selected .swatch-ring {
  border-color: var(--tfek-text);
}
.swatch:focus-visible {
  outline: 2px solid var(--tfek-text);
  outline-offset: 6px;
}

/* Mêmes proportions que EventTicket */
.ticket {
  background: var(--tfek-paper);
  color: var(--tfek-ink);
  border-radius: 18px;
  overflow: hidden;
}
.band {
  position: relative;
  overflow: hidden;
  background-color: var(--t-band);
  background-image: repeating-linear-gradient(
    90deg,
    color-mix(in srgb, var(--t-band-text) 4%, transparent) 0 1px,
    transparent 1px 7px
  );
  color: var(--t-band-text);
  padding: 26px 24px 24px;
  transition: background-color 0.25s ease;
}
.frame {
  position: absolute;
  inset: 10px;
  border-radius: 9px;
  border: 1px solid color-mix(in srgb, var(--t-band-text) 22%, transparent);
  pointer-events: none;
}
.logo {
  position: absolute;
  right: 22px;
  top: 20px;
  width: 90px;
  height: 90px;
  transform: rotate(-12deg);
  color: var(--t-stamp);
}
.number {
  position: relative;
  color: var(--t-stamp);
  letter-spacing: 0.14em;
}

/* Zones modifiables : soulignées en pointillés, en trait plein quand on écrit */
.editable {
  border: 0;
  border-bottom: 1.5px dashed color-mix(in srgb, currentColor 35%, transparent);
  border-radius: 0;
  background: transparent;
  color: inherit;
  outline: none;
  width: 100%;
  padding: 2px 0 4px;
  margin: 0;
  -webkit-appearance: none;
  appearance: none;
}
.editable:focus,
.editable:focus-within {
  border-bottom-style: solid;
  border-bottom-color: currentColor;
}
.editable::placeholder {
  color: inherit;
  opacity: 0.45;
}

.title {
  position: relative;
  display: block;
  margin: 72px 0 0;
  font-family: var(--tfek-font-display);
  font-size: clamp(1.7rem, 7.4vw, 2.4rem);
  line-height: 1.06;
  letter-spacing: -0.05em;
  min-height: calc(1.06em + 6px);
  resize: none;
  overflow: hidden;
  overflow-wrap: break-word;
}

.fields {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 16px;
  padding: 18px 20px;
}
.field {
  display: block;
  min-width: 0;
}
.wide {
  grid-column: span 2;
}
.key {
  display: block;
  color: var(--tfek-paper-muted);
}
.value {
  font-size: 17px;
  font-weight: 700;
}
.value.text {
  font-size: 16px;
  font-weight: 600;
  line-height: 1.35;
  font-family: var(--ion-font-family);
}

/* Date et heure : le texte du billet, avec le sélecteur natif posé dessus (invisible) */
.picker {
  position: relative;
  display: block;
  margin-top: 4px;
  cursor: pointer;
}
.picker .value {
  display: block;
  white-space: nowrap;
}
.picker input {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  opacity: 0;
  border: 0;
  padding: 0;
  margin: 0;
  font-size: 16px; /* évite le zoom d'iOS */
  cursor: pointer;
}
.field input.value.text {
  margin-top: 4px;
  font-size: 16px;
}
.add-end {
  margin-top: 6px;
  padding: 4px 0;
  border: 0;
  background: transparent;
  color: var(--tfek-paper-muted);
  cursor: pointer;
}
.end-row {
  display: flex;
  align-items: flex-end;
  gap: 8px;
}
.end-row .picker {
  flex: 1;
  min-width: 0;
}
.remove-end {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 36px;
  height: 36px;
  border: 0;
  border-radius: 50%;
  background: transparent;
  color: var(--tfek-paper-muted);
  font-size: 20px;
  cursor: pointer;
}

.perforation {
  position: relative;
  border-top: 1.5px dashed var(--tfek-paper-line);
  margin: 0 20px;
}
.perforation::before,
.perforation::after {
  content: '';
  position: absolute;
  top: -15px;
  width: 28px;
  height: 28px;
  border-radius: 50%;
  background: var(--t-bg);
}
.perforation::before {
  left: -35px;
}
.perforation::after {
  right: -35px;
}
.actions {
  display: flex;
  justify-content: space-between;
  gap: 8px;
  padding: 6px 8px 8px;
  opacity: 0.45;
}
.action {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  min-height: 44px;
  padding: 0 8px;
  white-space: nowrap;
  color: var(--tfek-ink);
  font: 600 13px/1 var(--ion-font-family);
}
.action ion-icon {
  font-size: 18px;
}

.section-title {
  margin-left: 0;
  margin-right: 0;
}
.description {
  display: block;
  min-height: 4.8em;
  color: var(--tfek-text);
  font: 400 16px/1.55 var(--ion-font-family);
  resize: none;
  overflow: hidden;
}
</style>
