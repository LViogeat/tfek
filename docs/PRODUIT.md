# tfek — vision produit et décisions

Ce document garde la trace du **pourquoi**. Le **comment** technique est dans [`CLAUDE.md`](../CLAUDE.md) et le [`README`](../README.md).

## Le problème

Les évènements Facebook étaient parfaits : une page par event, les infos, qui vient (Oui / Peut-être / Non), les annonces de l'organisateur. Mais plus personne n'est sur Facebook.

Aujourd'hui les events s'organisent dans un groupe WhatsApp ou Messenger :
- les **infos importantes** (heure, lieu, changements, quoi ramener) sont **noyées** dans la conversation ;
- l'organisateur **ne sait pas qui vient** (compter les 👍, relancer chacun…).

## La réponse tfek

Une **page par event**, partagée par un **simple lien** collé dans la conversation existante. tfek **complète** WhatsApp, il ne le remplace pas.

## Principes (validés avec le porteur du projet)

1. **Zéro barrière pour les invités.** Répondre = ouvrir le lien, cliquer Oui/Peut-être/Non, taper son prénom. **Jamais de compte obligatoire.** L'organisateur veut avant tout que les gens répondent.
2. **Inciter au compte, sans forcer.**
   - L'**organisateur** a intérêt à un compte (gérer, voir les réponses, publier des infos) : il est **obligatoire pour publier**, mais demandé **après** qu'il a rempli son event (il est déjà investi).
   - L'**invité** se voit proposer un compte *après* avoir répondu (« retrouve tes events partout »). S'il accepte, ses réponses passées sont rattachées.
   - Avec un compte : tableau de bord **« Organisés »** et **« Invitations »**.
3. **Connexion sans friction** : pas de mot de passe. Code à 6 chiffres par e-mail (ou lien magique), Google en option.
4. **Notifications sans coût** : SMS = payant → à éviter. Les annonces et relances partent **du téléphone de l'organisateur** (WhatsApp / SMS / partage natif) avec un message pré-rédigé contenant le lien. Plus tard : push web (gratuit) et e-mail (offres gratuites) pour ceux qui l'acceptent, en option.
5. **Confidentialité : simple par défaut, réglable si besoin.**
   - Défaut : visible par **quiconque a le lien**, liste des invités visible, +1 autorisés. Les events ne sont **pas listables**.
   - Options : qui voit les réponses (tout le monde avec les prénoms, le nombre seulement, ou l'organisateur seul, comme sur Facebook), interdire les +1.
   - Plus tard : events **publics découvrables**.
6. **Web app d'abord** (PWA), avec **Ionic + Vue + Capacitor** pour publier sur les stores plus tard sans réécrire.
7. **Plus tard, si l'app perce** : events sponsorisés. L'ambition est de prendre une petite part de marché aux conversations de groupe, où s'organisent aujourd'hui la plupart des évènements entre amis.
8. **Style « billet », version chic** (choisi après plusieurs pistes de maquettes) : app toujours en sombre, chaque invitation est un billet d'entrée (bandeau aux couleurs profondes avec fines rayures et liseré, **tampon rond « INVITATION · TFEK »** qui porte la marque, date et heure en police machine, ligne pointillée). L'organisateur choisit parmi 6 palettes : Noir et or, Bordeaux, Vert anglais, Bleu nuit, Terre cuite, Ivoire. Détails dorés, traits fins, pas de couleurs fluo. Le côté fun passe par le visuel, **pas par les textes** : ton sobre, **pas de point d'exclamation ni d'emoji dans l'interface** (les utilisateurs mettent ce qu'ils veulent dans leurs propres textes). Police unique : JetBrains Mono (titres en gras serré, texte, détails du billet), embarquée.
9. **Hébergé en France, conforme au RGPD** (décidé le 22/11/2026) : c'est un argument face à Facebook et WhatsApp. Données à Paris dès la mise en ligne de test, migration vers un hébergeur français avant le lancement public. Peu de données (un prénom suffit pour répondre), pas de pistage ni de cookie publicitaire, suppression et export du compte, durées de conservation définies.
10. **Mur de discussion : lire est libre, écrire demande un compte** (décidé le 22/11/2026). Le compte rend chaque message attribuable, donc modérable ; l'invité qui veut écrire est déjà impliqué, comme l'organisateur au moment de publier.

## Choix techniques et pourquoi

| Choix | Raison |
|---|---|
| Ionic + Vue + Capacitor | Une base de code → web, iOS, Android. Vue = préférence du porteur. |
| Supabase (vs Firebase) | Données très relationnelles (events, réponses, comptes) → Postgres. Coût prévisible, pas de verrouillage (auto-hébergeable). |
| Sessions anonymes Supabase pour les invités | Identité stable sans rien demander ; convertible en vrai compte. |
| Jeton de fusion (`merge_tokens`) | Rattacher les réponses d'un invité anonyme à un compte existant, de façon sûre. |
| Accès public via RPC par slug | « Qui a le lien peut voir » sans permettre de lister tous les events. |
| Supabase local + Mailpit en dev | Le porteur avait été bloqué par les e-mails de confirmation Supabase : en local, aucun vrai e-mail, aucune limite, comptes de test en 1 clic. |

## Ce qui existe (MVP v0.1)

- Créer / modifier / annuler un event (titre, date, fin optionnelle, lieu, description, couleur du billet, options de confidentialité)
- Page event : infos, ajout à l'agenda (.ics), lien carte, **dernière info mise en avant**, réponse Oui/Peut-être/Non + prénom + accompagnants, liste des invités groupée
- Organisateur : publier une info puis la partager, inviter, relancer, supprimer une info
- **Invités attendus** : l'organisateur ajoute des prénoms (« Alex, Inès et Sam »). L'invité qui ouvre le lien se reconnaît d'un appui (« C'est toi ? ») au lieu de taper son prénom, et l'organisateur voit qui n'a **pas encore répondu**. La relance cite ces prénoms. Aucune étape en plus pour l'invité (« Autre prénom » reste possible). Les invités ne voient que les prénoms encore libres, jamais les réponses des autres par ce biais.
- **Aperçu riche du lien** (WhatsApp, Messenger, iMessage, Telegram…) : image billet 1200 × 630 aux couleurs de l'event, titre, date, lieu et, si l'organisateur l'autorise, les réponses (« Alex, Inès et 10 autres viennent »). Rendu par des fonctions Vercel (`api/`), envoyé uniquement aux robots des messageries.
- **Dupliquer** un évènement (une semaine plus tard, avec les invités) ; **relancer** ceux qui n'ont pas répondu ou les « peut-être » ; **changement d'heure, de date ou de lieu** : info publiée automatiquement (« Nouvelle heure : … (au lieu de 20:00) ») et partage proposé
- Comptes : code e-mail, fusion invité → compte, tableau de bord Organisés / Invitations, prénom modifiable
- **Amis** (comptes seulement, jamais demandé à celui qui répond par le lien) : chacun a un **lien d'ami** à partager dans WhatsApp ; l'ouvrir rend amis tout de suite. Suggestions parmi les personnes croisées aux évènements (demande à accepter). Pas de recherche par e-mail, pour ne rien exposer. L'organisateur **invite ses amis d'un appui** : l'évènement apparaît dans leurs invitations (« À répondre ») sans passer par un message. Les amis sont repérés dans la liste des réponses.

## Feuille de route

Décidée le 22/11/2026. Le détail de chaque chantier est dans [`SPECS.md`](SPECS.md).

1. **Mise en ligne de test en France** : Supabase Paris, fonctions Vercel à Paris, SMTP Brevo, domaine. Pas-à-pas dans [`DEPLOIEMENT.md`](DEPLOIEMENT.md), puis vérifications sur de vrais téléphones.
2. ~~Dupliquer un évènement~~ (fait).
3. ~~Relancer les « peut-être »~~ (fait).
4. ~~Prévenir quand l'heure ou le lieu change~~ (fait).
5. **Socle RGPD** : supprimer son compte, effacer ses réponses, télécharger ses données, durées de conservation, pages légales.
6. **Co-organisateurs**, choisis parmi ses amis.
7. **Notifications** : e-mail pour les comptes, push web pour qui l'accepte, rappel la veille, changements, infos.
8. **Mur de discussion** : lecture libre, **compte obligatoire pour écrire**, suppression, signalement.
9. **Qui ramène quoi**.
10. **Sondage de date**.
11. **Migration vers un hébergeur français**, avant le lancement public.

Ensuite, sans ordre fixé :
- Poids du bundle (~330 Ko gzip) : découpage, chargement différé ; favicon (encore violet) au style billet.
- Image de couverture (stockage de fichiers).
- Connexion Google en production.
- Builds natifs iOS/Android + liens profonds (le lien magique ouvre aujourd'hui la version web ; le code à 6 chiffres marche partout).
- Suite de la couche sociale : visibilité « mes amis » (un évènement apparaît chez eux sans invitation), « tes amis qui y vont » dans l'aperçu. Toujours réservé aux comptes, **jamais imposé** à celui qui répond par le lien.
- ~~Validation des participants par l'organisateur~~ (fait : « Choisir qui vient », chantier 4 bis de `SPECS.md`).
- Idées en attente : events publics découvrables, events sponsorisés.
