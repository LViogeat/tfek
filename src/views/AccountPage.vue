<template>
  <ion-page>
    <ion-header>
      <ion-toolbar>
        <ion-buttons slot="start">
          <ion-back-button default-href="/" text="" />
        </ion-buttons>
        <ion-title>Mon compte</ion-title>
      </ion-toolbar>
    </ion-header>

    <ion-content>
      <div class="page-narrow">
        <ion-list inset>
          <ion-item>
            <ion-input
              v-model="name"
              label="Prénom affiché"
              label-placement="stacked"
              placeholder="Ton prénom"
              :maxlength="60"
              @ionBlur="saveName"
            />
          </ion-item>
          <ion-item lines="none">
            <ion-label>
              <p>E-mail</p>
              <h3>{{ currentUser?.email }}</h3>
            </ion-label>
          </ion-item>
        </ion-list>

        <div class="ion-padding">
          <ion-button expand="block" fill="outline" color="medium" @click="logout">Se déconnecter</ion-button>
          <ion-button expand="block" fill="clear" color="medium" :disabled="exporting" @click="exportData">
            <ion-icon slot="start" :icon="downloadOutline" />
            Télécharger mes données
          </ion-button>
        </div>

        <LegalLinks>
          <a href="#" class="delete-account" @click.prevent="confirmDelete">Supprimer mon compte</a>
        </LegalLinks>
      </div>
    </ion-content>
  </ion-page>
</template>

<script setup lang="ts">
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import {
  IonPage, IonHeader, IonToolbar, IonTitle, IonContent, IonButtons, IonBackButton, IonButton,
  IonList, IonItem, IonInput, IonLabel, IonIcon, toastController, onIonViewWillEnter,
} from '@ionic/vue'
import { downloadOutline } from 'ionicons/icons'
import LegalLinks from '@/components/LegalLinks.vue'
import { currentUser, isRegistered, signOut } from '@/lib/auth'
import { confirmDeleteAccount, downloadMyData } from '@/lib/account'
import { getMyDisplayName, listOrganized, setMyDisplayName } from '@/lib/events'
import { isOver } from '@/lib/format'

const router = useRouter()
const name = ref('')
const exporting = ref(false)
let savedName = ''

onIonViewWillEnter(async () => {
  if (!isRegistered.value || !currentUser.value) {
    await router.replace('/login?redirect=/account')
    return
  }
  savedName = (await getMyDisplayName(currentUser.value.id)) ?? ''
  name.value = savedName
})

async function saveName() {
  const n = name.value.trim()
  if (!currentUser.value || !n || n === savedName) return
  let message = 'Prénom enregistré'
  try {
    await setMyDisplayName(currentUser.value.id, n)
    savedName = n
  } catch {
    message = 'Le prénom n’a pas pu être enregistré'
  }
  const t = await toastController.create({ message, duration: 2000, position: 'top' })
  await t.present()
}

async function toast(message: string, color?: string) {
  const t = await toastController.create({ message, color, duration: 3000, position: 'top' })
  await t.present()
}

async function exportData() {
  exporting.value = true
  try {
    await downloadMyData()
  } catch (e) {
    await toast(`Tes données n’ont pas pu être téléchargées : ${(e as Error).message}`, 'danger')
  } finally {
    exporting.value = false
  }
}

async function confirmDelete() {
  const user = currentUser.value
  if (!user) return
  try {
    const upcoming = (await listOrganized(user.id)).filter((e) => !e.cancelled_at && !isOver(e)).length
    const deleted = await confirmDeleteAccount({ header: 'Supprimer ton compte ?', upcoming })
    if (deleted) await router.replace('/')
  } catch (e) {
    await toast(`Le compte n’a pas pu être supprimé : ${(e as Error).message}`, 'danger')
  }
}

async function logout() {
  await signOut()
  await router.replace('/')
}
</script>

<style scoped>
.delete-account {
  flex-basis: 100%;
  text-align: center;
}
</style>
