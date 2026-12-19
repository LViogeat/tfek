# Mise en ligne

> ⚠️ **Après la première mise en ligne, ne plus modifier `supabase/migrations/20261121000000_init.sql`.**
> Tout changement de schéma passe par une nouvelle migration (`npx supabase migration new <nom>`).

## Choix retenu (01/12/2026) : le VPS Hostinger, à côté de sweet-waters et du SIRH

Tout tourne sur le VPS `194.164.76.215` (1 vCPU, 3,8 Go de RAM), en `docker compose` dans `/opt/tfek`,
comme le SIRH dans `/opt/sirh`. Pas de Supabase cloud ni de Vercel, aucun jeton à fournir.

| Service | Rôle | RAM mesurée |
|---|---|---|
| `db` (`supabase/postgres`) | la base, même image qu'en local | ~80 Mo |
| `auth` (GoTrue) | sessions, invités anonymes, comptes | ~10 Mo |
| `rest` (PostgREST) | l'API des tables et des RPC | ~10 Mo |
| `preview` (Node) | aperçu du lien : `deploy/preview/server.ts`, même logique que `api/` | ~40 Mo |
| `web` (Caddy) | passerelle : l'app, `/auth/v1`, `/rest/v1`, robots des messageries | ~15 Mo |
| `migrate` | applique `supabase/migrations` au démarrage, puis s'arrête | — |

Soit **~155 Mo**. Sur le disque, l'image `supabase/postgres` pèse 1,7 Go. Le Caddy de sweet-waters
(ports 80 et 443) termine le HTTPS et renvoie `tfek.govetia.com` vers la passerelle `tfek-web`.
L'app appelle Supabase sur sa propre origine (`https://tfek.govetia.com/auth/v1`, `/rest/v1`).

**Connexion sans e-mail** (décision du 01/12/2026) : `AUTH_MODE=password`, les organisateurs se
connectent avec e-mail et mot de passe (le compte est créé à la première connexion), rien n'est envoyé.
Pas de « mot de passe oublié » : le réinitialiser à la main (voir plus bas). Plus tard, Brevo (gratuit) :
remplir `SMTP_*` dans `deploy/.env`, passer `AUTH_MODE=code`, reconstruire `web`.

### En une commande

Depuis le terminal du VPS (hPanel → VPS → Terminal, utilisable sur téléphone), une fois le DNS ajouté (étape 2) :

```bash
curl -fsSL https://raw.githubusercontent.com/LViogeat/tfek/main/deploy/installer-vps.sh | bash
```

Le script fait les étapes 1, 3 et 4 ci-dessous, garde une copie de `compose.sirh.yaml` et s'arrête sans rien
toucher à sweet-waters si ce fichier n'a pas la forme attendue. Relancé, il met à jour.

### 1. Le serveur

```bash
git clone https://github.com/LViogeat/tfek.git /opt/tfek
cd /opt/tfek
cp deploy/.env.example deploy/.env && chmod 600 deploy/.env
docker run --rm -v "$PWD/deploy:/d" node:22-alpine node /d/generer-secrets.mjs >> deploy/.env
docker network ls | grep sweet-waters      # vérifier RESEAU_PROXY dans deploy/.env
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
docker compose -f deploy/docker-compose.yml --env-file deploy/.env logs migrate   # « Base à jour »
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8002/            # 200
```

La première construction (dépendances npm et build de l'app) prend quelques minutes sur le seul vCPU.

### 2. Le domaine

Enregistrement `A` chez le gestionnaire DNS de `govetia.com` :

| Type | Nom | Valeur | TTL |
|---|---|---|---|
| `A` | `tfek` | `194.164.76.215` | 300 |

`dig +short A tfek.govetia.com` doit répondre avant l'étape suivante.

### 3. Le Caddy de sweet-waters

Comme pour le SIRH (voir `docs/02-deploiement.md` du dépôt `sirh-pedagogique-meridien`), le site passe par
`CADDY_EXTRA_CONFIG`, dans le fichier d'appoint `/opt/sweet-waters/compose.sirh.yaml`. On **ajoute** le bloc
de tfek à la même variable, sans retirer celui du SIRH :

```yaml
services:
  php:
    environment:
      CADDY_EXTRA_CONFIG: |
        sirh-api.govetia.com {
            reverse_proxy sirh-api:8000
        }
        tfek.govetia.com {
            reverse_proxy tfek-web:80
        }
```

Puis recréer le seul conteneur `php` (une trentaine de secondes d'interruption pour sweet-waters) :

```bash
cd /opt/sweet-waters
docker compose --env-file .env.prod -f compose.prod.yaml -f compose.sirh.yaml up -d --no-build --no-deps php
docker exec sweet-waters-backend-php-1 printenv CADDY_EXTRA_CONFIG   # les deux blocs
```

Le certificat est demandé au premier appel de `https://tfek.govetia.com`.

### 4. Vérifier

```bash
curl -s https://tfek.govetia.com/auth/v1/health -H "apikey: $(grep ^ANON_KEY /opt/tfek/deploy/.env | cut -d= -f2)"
curl -s -A "WhatsApp/2.23" https://tfek.govetia.com/e/<slug> | grep og:
```

Puis les vérifications sur téléphone du chantier 1 de `SPECS.md`.

### Depuis GitHub Actions

Le workflow « Déployer » (`.github/workflows/deployer.yml`, lancement manuel) se connecte au VPS en SSH
et exécute `deploy/installer-vps.sh` : première installation ou mise à jour de `main`. Les sessions Claude
dans le cloud ne peuvent pas ouvrir de connexion SSH, GitHub Actions si.

Mise en place, une seule fois, sur le Mac :

```bash
ssh-keygen -t ed25519 -N "" -C "github-actions-tfek" -f ~/.ssh/tfek_deploy
cat ~/.ssh/tfek_deploy.pub                       # la clé publique, une ligne « ssh-ed25519 … »
ssh-keyscan -t ed25519 194.164.76.215            # l'empreinte du serveur (facultatif)
```

1. Hostinger (hPanel → VPS → Clés SSH) : ajouter le contenu de `tfek_deploy.pub`.
2. GitHub → dépôt → Settings → Secrets and variables → Actions → New repository secret :
   - `VPS_HOST` : `194.164.76.215`
   - `VPS_SSH_KEY` : tout le contenu de `~/.ssh/tfek_deploy` (la clé privée, lignes `BEGIN` et `END` comprises)
   - `VPS_KNOWN_HOSTS` (facultatif) : la ligne renvoyée par `ssh-keyscan`
3. Actions → Déployer → Run workflow.

La clé privée ne va que dans le secret GitHub : ni dans le chat, ni dans le dépôt. Pour couper l'accès,
retirer la clé chez Hostinger (ou de `/root/.ssh/authorized_keys`).

### Mettre à jour

```bash
cd /opt/tfek && git pull
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
```

Les nouvelles migrations s'appliquent toutes seules (`migrate`, suivi dans `supabase_migrations.schema_migrations`).

### Sauvegarde

Les données sont réelles : une sauvegarde par nuit, gardée 14 jours (`crontab -e` sur le VPS) :

```
15 3 * * * docker exec tfek-db-1 pg_dump -U postgres -Fc -n public -n auth postgres > /root/tfek-$(date +\%F).dump && find /root -name 'tfek-*.dump' -mtime +14 -delete
```

### Réinitialiser un mot de passe (mode sans e-mail)

```bash
docker exec -i tfek-db-1 psql -U postgres -c \
  "update auth.users set encrypted_password = extensions.crypt('nouveau-mdp', extensions.gen_salt('bf')) where email = 'personne@exemple.fr'"
```

### Tester ce déploiement ailleurs

N'importe quelle machine avec Docker : `docker network create proxy-test`, `RESEAU_PROXY=proxy-test` et
`PUBLIC_URL=http://localhost:8002` dans `deploy/.env`, puis la même commande `up`. Derrière un proxy qui
inspecte le TLS, construire avec `--secret id=ca,src=<certificat du proxy>`.

---

# Autre voie : Supabase cloud + Vercel

Écartée pour l'instant, gardée si le VPS devient trop juste. Une tentative par API avait échoué : le jeton
enregistré pour `api.supabase.com` dans l'environnement cloud est refusé (401 « JWT could not be decoded »,
encore vrai le 01/12/2026). Ce n'est pas un jeton d'accès personnel `sbp_…`.

## Deux façons de faire

### A. Claude fait tout (le plus simple)

À demander dans une nouvelle session : « fais la mise en ligne de test, voir docs/DEPLOIEMENT.md ».

1. Créer un compte sur supabase.com, puis **Account → Access Tokens → Generate new token**.
   Le jeton commence par **`sbp_`** (ce n'est ni la clé `anon`/`publishable`, ni la `service_role`, ni un JWT `eyJ…`).
2. Créer un compte sur vercel.com (connexion avec GitHub), puis **Settings → Tokens → Create**.
3. Claude ouvre un formulaire sécurisé pour chaque jeton (`api.supabase.com`, puis `api.vercel.com`) :
   ne jamais les coller dans le chat.
4. Claude crée le projet Supabase (région Paris, `eu-west-3`), exécute le schéma, configure l'auth,
   crée le projet Vercel et déploie, puis vérifie le site.
5. Une fois fini, supprimer les jetons des réglages de l'environnement si on ne veut pas les garder.

Notes pour Claude :
- API de gestion Supabase : `POST /v1/projects` (création), `POST /v1/projects/{ref}/database/query`
  (exécuter `…_init.sql`, **sans** `seed.sql`), `PATCH /v1/projects/{ref}/config/auth` (voir la liste
  des réglages plus bas), `GET /v1/projects/{ref}/api-keys` (clé publishable).
- Le proxy injecte le jeton : ne pas envoyer d'en-tête `Authorization` soi-même.
- L'environnement par défaut n'a aucun hôte autorisé : enregistrer un jeton autorise aussi son hôte.
  Pour vérifier le site déployé (`*.vercel.app`, `<ref>.supabase.co`), il faudra peut-être
  autoriser ces hôtes (l'utilisateur a refusé la création d'un environnement dédié « tfek »).

### B. À la main depuis les sites (≈ 10 minutes, aucun jeton à donner)

**1. Supabase**

1. supabase.com → **New project** (région : Paris). Garder le mot de passe de la base quelque part.
2. **SQL Editor** → coller tout le contenu de `supabase/migrations/20261121000000_init.sql` → Run.
   (Ne pas exécuter `seed.sql` : ce sont des données de test locales.)
3. **Authentication → Sign In / Providers** :
   - activer **Allow anonymous sign-ins** (les invités répondent sans compte) ;
   - Email : activé, **Confirm email** désactivé, longueur du code (OTP) : **6**.
4. **Authentication → URL Configuration** :
   - Site URL : l'adresse Vercel (étape 2), par exemple `https://tfek.vercel.app` ;
   - Redirect URLs : `https://tfek.vercel.app/**`.
5. **Authentication → Emails → Templates** : pour **Magic link** et **Confirm signup**,
   sujet « Ton code de connexion tfek » et corps = contenu de `supabase/templates/magic_link.html`
   (et `confirmation.html`). Le code `{{ .Token }}` doit rester dans le modèle.
6. **Project Settings → API** : noter l'**URL du projet** et la **clé publishable** (`sb_publishable_…`).

**2. Vercel**

1. vercel.com → **Add New → Project** → importer le dépôt GitHub `LViogeat/tfek`.
2. Framework : **Vite** (détecté). Build : `npm run build`, dossier de sortie : `dist`.
3. Variables d'environnement :

   | Nom | Valeur |
   |---|---|
   | `VITE_SUPABASE_URL` | URL du projet Supabase (`https://<ref>.supabase.co`) |
   | `VITE_SUPABASE_PUBLISHABLE_KEY` | clé publishable (`sb_publishable_…`) |
   | `VITE_PUBLIC_URL` | l'adresse Vercel, sans `/` final (ex. `https://tfek.vercel.app`) |

   Les fonctions de l'aperçu du lien (`api/`) lisent ces mêmes variables à l'exécution.

4. **Deploy**. Ensuite, chaque fusion dans `main` redéploie automatiquement.
5. Si l'adresse Vercel finale diffère de celle mise dans Supabase (étape 1.4), corriger la Site URL
   et les Redirect URLs, puis `VITE_PUBLIC_URL` et redéployer.

`vercel.json` (à la racine) renvoie toutes les routes vers `index.html` : sans lui, ouvrir directement
un lien `/e/<slug>` donnerait une 404. Il envoie aussi les robots des messageries (repérés à leur
user-agent) vers `/api/event-preview`, qui sert les balises Open Graph, et `/og/<slug>` vers
`/api/og`, qui dessine l'image du billet.

**Vérifier l'aperçu du lien** après déploiement :

```bash
curl -A "WhatsApp/2.23" https://tfek.vercel.app/e/<slug>
```

La réponse doit contenir `og:title` et `og:image` ; ouvrir l'adresse de `og:image` dans un navigateur
montre l'image. Le débogueur de partage de Facebook (developers.facebook.com/tools/debug) affiche
l'aperçu tel que Messenger le verra et permet de vider son cache.

**3. Sur le téléphone**

Ouvrir l'adresse Vercel. « Ajouter à l'écran d'accueil » l'installe comme une app (PWA).

## Limites connues de cette version de test

- **E-mails** : sans SMTP configuré, Supabase n'envoie les codes de connexion **qu'aux adresses des
  membres de l'organisation Supabase** (et environ 2 par heure). Toi tu peux te connecter et créer
  des events ; tes amis peuvent répondre (pas besoin de compte) mais pas créer de compte.
  Pour ouvrir à tous : brancher un SMTP gratuit (Resend ou Brevo) dans **Authentication → Emails → SMTP**.
- **Aperçu du lien** : les dates de l'aperçu sont à l'heure de Paris (les events n'ont pas de fuseau).
  WhatsApp garde un aperçu en cache par adresse : les messages partagés depuis l'app ajoutent
  `?r=<empreinte de l'image>` au lien pour que les rappels montrent les réponses à jour.
- **Connexion Google** : désactivée (`VITE_ENABLE_GOOGLE=false`), à configurer plus tard si besoin.
