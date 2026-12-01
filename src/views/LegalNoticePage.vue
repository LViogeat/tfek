<template>
  <ion-page>
    <ion-header>
      <ion-toolbar>
        <ion-buttons slot="start">
          <ion-back-button default-href="/" text="" />
        </ion-buttons>
        <ion-title>Mentions légales</ion-title>
      </ion-toolbar>
    </ion-header>

    <ion-content>
      <article class="page-narrow legal ion-padding">
        <h1 class="disp">Mentions légales</h1>

        <h2>Éditeur</h2>
        <p>
          {{ legal.editor }}<template v-if="legal.editorAddress">, {{ legal.editorAddress }}</template><br />
          <a :href="`mailto:${legal.contact}`">{{ legal.contact }}</a>
        </p>

        <h2>Directeur de la publication</h2>
        <p>{{ legal.editor }}</p>

        <h2>Hébergeur</h2>
        <p>
          {{ legal.host.name }}<br />
          {{ legal.host.address }}<br />
          <a :href="legal.host.website" target="_blank" rel="noopener">{{ legal.host.website.replace('https://', '') }}</a>
        </p>

        <h2>Données personnelles</h2>
        <p><router-link to="/confidentialite">Confidentialité</router-link></p>

        <LegalLinks />
      </article>
    </ion-content>
  </ion-page>
</template>

<script setup lang="ts">
import { IonPage, IonHeader, IonToolbar, IonTitle, IonContent, IonButtons, IonBackButton } from '@ionic/vue'
import LegalLinks from '@/components/LegalLinks.vue'
import { legal } from '@/lib/legal'
</script>

<style src="./legal.css" scoped></style>
