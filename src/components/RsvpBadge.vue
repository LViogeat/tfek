<template>
  <ion-badge class="mono" :color="meta.color">{{ meta.label }}</ion-badge>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { IonBadge } from '@ionic/vue'
import type { RsvpApproval, RsvpStatus } from '@/lib/events'

const props = defineProps<{ status: RsvpStatus; approval?: RsvpApproval | null }>()

const META: Record<RsvpStatus, { label: string; color: string }> = {
  going: { label: 'Je viens', color: 'success' },
  maybe: { label: 'Peut-être', color: 'warning' },
  declined: { label: 'Absent', color: 'medium' },
}

const APPROVAL: Partial<Record<RsvpApproval, { label: string; color: string }>> = {
  pending: { label: 'En attente', color: 'medium' },
  refused: { label: 'Non retenu', color: 'medium' },
}

// Une réponse en attente ou refusée par l'organisateur l'emporte sur « Je viens »
const meta = computed(() => (props.approval && APPROVAL[props.approval]) || META[props.status])
</script>

<style scoped>
ion-badge {
  --padding-start: 8px;
  --padding-end: 8px;
  --padding-top: 5px;
  --padding-bottom: 5px;
  border-radius: 6px;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.04em;
  text-transform: uppercase;
}
</style>
