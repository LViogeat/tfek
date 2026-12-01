# Registre des traitements

Tenu à jour à chaque chantier (voir [`SPECS.md`](SPECS.md) §5.6). Les pages publiques sont `/confidentialite`
et `/mentions-legales` ; leurs coordonnées sont dans `src/lib/legal.ts`.

## Responsable du traitement

Louis-Adrien Viogeat, en personne physique, `contact@govetia.com`. À la création de la société Govetia, passer
les deux pages au nom de la société (raison sociale, siège, SIREN). À faire relire par un juriste avant le
lancement public.

## Traitement : fonctionnement de tfek

| | |
|---|---|
| Finalité | Créer des évènements, y répondre, montrer les réponses à l'organisateur et, selon ses réglages, aux invités |
| Base légale | Exécution du service demandé (art. 6.1.b) |
| Personnes | Organisateurs (comptes), invités (sans compte, identifiant anonyme), amis |
| Données | Prénom, réponse, accompagnants, « c'est moi » ; pour les comptes : e-mail, mot de passe (haché par GoTrue), évènements, prénoms des invités ajoutés, infos publiées, amitiés |
| Destinataires | L'organisateur de l'évènement ; les invités selon « Qui voit les réponses » ; les robots des messageries pour l'aperçu du lien (titre, date, prénoms si la liste est publique) |
| Hébergement | VPS Hostinger (Hostinger International Ltd, Chypre). **Lieu du centre de données à confirmer dans hPanel** (affiché « Union européenne » en attendant) |
| Transferts hors UE | Aucun |
| Cookies | Aucun : la session est dans le `localStorage`, nécessaire au fonctionnement, pas de bandeau |

## Durées de conservation

Validées le 22/11/2026. Appliquées chaque nuit à 3 h 17 UTC par `pg_cron` (`apply_retention()`, migration
`20261201000000_rgpd.sql`).

| Donnée | Durée | Où |
|---|---|---|
| Évènement, avec réponses, infos, listes | 24 mois après sa date (fin, sinon début) | `apply_retention` |
| Compte anonyme | 6 mois après le dernier évènement auquel il a répondu, 30 jours sans réponse | `apply_retention` |
| Jetons de fusion | à expiration (1 jour) | `apply_retention` |
| Compte inscrit inactif | 3 ans sans connexion, après un e-mail d'avertissement 30 jours avant | **chantier 7** (pas d'e-mail aujourd'hui) |

## Droits des personnes

| Droit | Comment |
|---|---|
| Accès, portabilité | « Mon compte » → « Télécharger mes données » (`export_my_data`, fichier `tfek-mes-donnees.json`). Un invité sans compte : par e-mail |
| Effacement | « Mon compte » → « Supprimer mon compte » ; sans compte : accueil → « Effacer » (`delete_my_account`) |
| Rectification | Prénom dans « Mon compte » ; sa réponse sur la page de l'évènement |
| Opposition, limitation | Par e-mail à `contact@govetia.com` |

## Sous-traitants

| Sous-traitant | Rôle | Contrat de traitement |
|---|---|---|
| Hostinger | Serveur (base, authentification, app) | à accepter |
| Brevo | E-mails de connexion, plus tard | à accepter au moment de l'activer |

## Règle pour les prochains chantiers

Toute nouvelle table liée à un `user_id` : la traiter dans `merge_anonymous_user`, `export_my_data`, la cascade
de `delete_my_account` (co-organisateurs : transfert au plus ancien) et `apply_retention`, puis mettre à jour
ce registre et `/confidentialite`.
