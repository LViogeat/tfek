<template>
  <ion-page>
    <ion-header>
      <ion-toolbar>
        <ion-buttons slot="start">
          <ion-back-button default-href="/" text="" />
        </ion-buttons>
        <ion-title>Confidentialité</ion-title>
      </ion-toolbar>
    </ion-header>

    <ion-content>
      <article class="page-narrow legal ion-padding">
        <h1 class="disp">Confidentialité</h1>
        <p class="lbl muted">Mise à jour le {{ legal.updatedAt }}</p>

        <h2>Responsable du traitement</h2>
        <p>
          {{ legal.editor }}<template v-if="legal.editorAddress">, {{ legal.editorAddress }}</template>.
          Contact : <a :href="`mailto:${legal.contact}`">{{ legal.contact }}</a>.
        </p>

        <h2>Ce que tfek enregistre</h2>
        <ul>
          <li>
            <strong>Quand tu réponds</strong> : le prénom que tu donnes, ta réponse, le nombre de personnes
            qui t’accompagnent et, si tu le choisis, ton prénom dans la liste de l’organisateur. Un
            identifiant sans nom est créé sur ton appareil. Ni e-mail, ni numéro de téléphone.
          </li>
          <li>
            <strong>Quand tu organises</strong> : ton e-mail, ton mot de passe (chiffré), ton prénom, tes
            évènements, les prénoms des invités que tu ajoutes et les infos que tu publies.
          </li>
          <li><strong>Amis</strong> : les comptes avec qui tu es ami, et les demandes en cours.</li>
        </ul>
        <p>
          Pas de publicité, pas de mesure d’audience, pas de revente. Pas de cookie : la session est gardée
          dans le stockage de ton navigateur, seulement pour que l’appli fonctionne.
        </p>

        <h2>Pourquoi</h2>
        <p>
          Uniquement pour faire fonctionner tfek : afficher les évènements, enregistrer les réponses, les
          montrer à l’organisateur et, selon ses réglages, aux autres invités. Base légale : l’exécution du
          service que tu utilises (article 6.1.b du RGPD).
        </p>

        <h2>Qui les voit</h2>
        <p>
          L’organisateur voit les réponses à son évènement. Les invités voient ce que l’organisateur choisit
          de montrer : la liste des réponses, leur nombre seul, ou rien. Toute personne qui a le lien voit
          l’évènement.
        </p>

        <h2>Combien de temps</h2>
        <table>
          <tbody>
            <tr>
              <th scope="row">Évènement, avec ses réponses et ses infos</th>
              <td>24 mois après sa date</td>
            </tr>
            <tr>
              <th scope="row">Réponses sans compte</th>
              <td>6 mois après le dernier évènement auquel tu as répondu</td>
            </tr>
            <tr>
              <th scope="row">Compte</th>
              <td>jusqu’à sa suppression, ou après 3 ans sans connexion</td>
            </tr>
          </tbody>
        </table>

        <h2>Où</h2>
        <p>
          Les données sont hébergées par {{ legal.host.name }}, sur un serveur situé {{ legal.host.location }}.
          Elles ne sont transmises à personne d’autre.
        </p>

        <h2>Tes droits</h2>
        <p>
          Tu peux accéder à tes données, les corriger, les effacer, les récupérer, t’opposer à leur
          traitement ou le limiter.
        </p>
        <ul>
          <li>Avec un compte : « Mon compte », puis « Télécharger mes données » ou « Supprimer mon compte ».</li>
          <li>Sans compte : sur l’accueil, « Effacer » sous tes réponses sur cet appareil.</li>
          <li>Pour le reste : <a :href="`mailto:${legal.contact}`">{{ legal.contact }}</a>.</li>
        </ul>
        <p>
          Tu peux aussi adresser une réclamation à la CNIL :
          <a href="https://www.cnil.fr/fr/plaintes" target="_blank" rel="noopener">cnil.fr</a>.
        </p>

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
