# Guide d'initialisation

## Introduction

Ce document explique comment initialiser l'application en utilisant le nouveau script d'initialisation unifié.


## Fonctionnalités du script d'initialisation

Le script `initialize.py` effectue les opérations suivantes :

1. **Vérification de l'environnement** : S'assure que Docker est en cours d'exécution
2. **Configuration des fichiers d'environnement** : 
   - Crée/met à jour le fichier `.env` principal avec les bonnes variables
   - Configure le fichier `.env` du frontend
3. **Vérification et initialisation de la base de données** : 
   - Vérifie si la base de données est déjà initialisée
   - Si nécessaire, exécute le script `setup/init-supabase-db.sh` pour initialiser la structure de la base de données
4. **Configuration de Kong** : Ajoute les routes nécessaires pour l'authentification
5. **Configuration du conteneur Auth** : Met à jour les variables d'environnement pour le service d'authentification
6. **Mise à jour du frontend** : Modifie le fichier `Auth.tsx` pour ajouter l'option `emailRedirectTo`
7. **Démarrage des services** : Lance tous les services nécessaires (Supabase, frontend)
8. **Correction des permissions** : Applique les permissions nécessaires au schéma `auth` dans PostgreSQL
9. **Vérification finale** : S'assure que tous les services sont en cours d'exécution

## Relation avec les autres scripts d'initialisation

Le projet contient plusieurs scripts d'initialisation qui ont des rôles complémentaires :

### Scripts dans le répertoire `setup/`

1. **Scripts SQL (`init_*.sql`)** :
   - Définissent la structure de la base de données (schémas, tables, rôles, permissions)
   - Sont essentiels pour la première création de la structure de la base de données

2. **Script `init-supabase-db.sh`** :
   - Orchestre l'exécution des scripts SQL dans le bon ordre
   - Est appelé automatiquement par `initialize.py` si la base de données n'est pas initialisée

3. **Script `init-git-repo.sh`** :
   - Utilisé pour initialiser le dépôt Git (indépendant de l'initialisation de l'application)

### Script `install.sh` à la racine du projet

- Installe les dépendances système nécessaires (Docker, Docker Compose, Caddy)
- Doit être exécuté une seule fois lors de la configuration initiale du système
- Est indépendant de `initialize.py` qui se concentre sur la configuration de l'application

## Comment utiliser le script d'initialisation

### Première utilisation

Pour initialiser l'application pour la première fois :

```bash
python initialize.py
```

Le script va :
1. Vérifier si la base de données est déjà initialisée, sinon l'initialiser automatiquement
2. Configurer tous les fichiers nécessaires
3. Démarrer les services
4. Vérifier que tout fonctionne correctement

### Utilisation après mise à jour

Si vous avez mis à jour l'application ou si vous rencontrez des problèmes, vous pouvez relancer le script d'initialisation :

```bash
python initialize.py
```

Le script détectera les fichiers existants et ne les remplacera que si nécessaire.

## Résolution des problèmes courants

Si vous rencontrez des problèmes après l'initialisation, voici quelques étapes de dépannage :

1. **Problèmes de connexion à Supabase** : Vérifiez que tous les services Supabase sont en cours d'exécution avec `docker ps`
2. **Problèmes d'authentification** : Vérifiez les logs du service Auth avec `docker logs supabase-auth`
3. **Problèmes de frontend** : Vérifiez les logs du frontend avec `docker logs frontend`

Si les problèmes persistent, vous pouvez essayer de redémarrer complètement les services :

```bash
docker compose --env-file .env -f docker-compose.supabase.yml down
docker compose -f down
python initialize.py
```

## Modifications apportées par le script

Le script d'initialisation apporte les modifications suivantes à l'application :

### Fichier `.env`

- Active l'auto-confirmation des emails (`ENABLE_EMAIL_AUTOCONFIRM=true`)
- Active l'inscription par email (`ENABLE_EMAIL_SIGNUP=true`)
- Désactive la restriction d'inscription (`DISABLE_SIGNUP=false`)
- Configure l'URL du site (`SITE_URL=http://localhost:3030`)
- Configure les URLs de redirection (`ADDITIONAL_REDIRECT_URLS=http://localhost:3030`)

### Fichier `.env` du frontend

- Configure l'URL de l'API Supabase (`VITE_SUPABASE_API_URL=http://localhost:8000`)
- Configure la clé anonyme (`VITE_ANON_KEY=...`)

### Fichier `kong.yml`

- Ajoute les routes nécessaires pour l'authentification (`/auth/v1/verify`, `/auth/v1/signup`, `/auth/v1/token`)

### Fichier `docker-compose.supabase.yml`

- Configure les variables d'environnement du service Auth pour activer l'auto-confirmation des emails

### Fichier `Auth.tsx`

- Ajoute l'option `emailRedirectTo` à la fonction `signUp`

### Base de données PostgreSQL

- Corrige les permissions pour le schéma `auth`
- Configure le `search_path` pour l'utilisateur `supabase_auth_admin`
