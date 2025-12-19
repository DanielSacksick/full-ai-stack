# Guide de Dépannage Supabase

## Date de création: 15/04/2025
## Dernière mise à jour: 15/04/2025

## Problème: Erreur "Database error querying schema" lors de l'authentification

### Symptômes

Lors de l'utilisation de l'API d'authentification Supabase, l'erreur suivante est retournée :

```json
{
  "code": 500,
  "error_code": "unexpected_failure",
  "msg": "Database error querying schema",
  "error_id": "38dec0d4-28e3-4292-b33d-800624d1ef66"
}
```

Dans les logs du service d'authentification, on peut voir l'erreur détaillée :

```
{"component":"api","error":"error finding user: ERROR: relation \"users\" does not exist (SQLSTATE 42P01)","level":"error","method":"POST","msg":"500: Database error querying schema"}
```

### Cause

Ce problème est causé par une configuration incorrecte du `search_path` PostgreSQL pour l'utilisateur `supabase_auth_admin`. Le service d'authentification tente d'accéder à la table `users` sans spécifier le schéma `auth`, mais le `search_path` par défaut ne contient pas le schéma `auth` en premier.

### Solution

1. **Vérifier que la table `users` existe dans le schéma `auth`**

   ```sql
   \dt auth.*
   ```

2. **Initialiser le schéma d'authentification si nécessaire**

   Si la table `users` n'existe pas, exécuter le script d'initialisation :

   ```bash
   cat /setup/init_auth_schema.sql | docker exec -i postgres psql -U postgres -d postgres
   ```

3. **Corriger les permissions**

   ```bash
   cat /setup/fix_auth_permissions.sql | docker exec -i postgres psql -U postgres -d postgres
   ```

4. **Configurer le `search_path` pour l'utilisateur `supabase_auth_admin`**

   Cette étape est cruciale pour résoudre le problème :

   ```sql
   ALTER ROLE supabase_auth_admin SET search_path TO auth, public;
   ```

5. **Redémarrer le service d'authentification**

   ```bash
   docker restart supabase-auth
   ```

### Vérification

Après avoir appliqué la solution, l'erreur "Database error querying schema" devrait être résolue. Si vous tentez de vous connecter avec des identifiants inexistants, vous devriez maintenant recevoir une erreur 400 "Invalid login credentials" au lieu de l'erreur 500 précédente.

### Notes techniques

- Le `search_path` PostgreSQL détermine l'ordre dans lequel les schémas sont recherchés lors de l'accès aux objets de la base de données sans spécifier explicitement le schéma.
- Cette configuration est particulièrement importante pour les services comme GoTrue (le service d'authentification de Supabase) qui ne qualifient pas toujours les noms de tables avec leur schéma.
- Cette solution est similaire au problème précédemment résolu avec Supabase Studio, où l'ajout du service postgres-meta était nécessaire pour afficher correctement les schémas et créer des tables.

### Références

- [Documentation PostgreSQL sur search_path](https://www.postgresql.org/docs/current/ddl-schemas.html#DDL-SCHEMAS-PATH)
- [Documentation Supabase sur l'authentification](https://supabase.com/docs/guides/auth)

## Consolidation des scripts de correction

### Problème

Précédemment, l'application nécessitait l'exécution de plusieurs scripts de correction (`fix_*.py`) pour fonctionner correctement. Cette approche présentait plusieurs inconvénients :

- **Complexité opérationnelle** : Nécessité d'exécuter de multiples scripts au démarrage
- **Maintenance difficile** : Corrections dispersées dans différents fichiers
- **Risque d'erreurs** : Dépendance à l'ordre d'exécution des scripts
- **Expérience utilisateur** : Solution non "prête à l'emploi"

### Solution

Nous avons consolidé tous les scripts de correction en un seul script d'initialisation (`initialize.py`) qui applique toutes les modifications nécessaires en une seule étape.

```bash
python initialize.py
```

Ce script effectue les opérations suivantes :

1. **Vérification de l'environnement** : S'assure que Docker est en cours d'exécution
2. **Configuration des fichiers d'environnement** : Configure les fichiers `.env` principal et frontend
3. **Configuration de Kong** : Ajoute les routes nécessaires pour l'authentification
4. **Configuration du conteneur Auth** : Met à jour les variables d'environnement
5. **Mise à jour du frontend** : Modifie le fichier `Auth.tsx` pour l'authentification
6. **Démarrage des services** : Lance tous les services nécessaires
7. **Correction des permissions** : Applique les permissions au schéma `auth`
8. **Vérification finale** : S'assure que tous les services fonctionnent

Pour plus de détails, consultez le fichier `Documentation/INITIALIZATION.md`.

### Notes techniques

- Les scripts de correction originaux (`fix_*.py`) ont été conservés à titre de référence dans le répertoire `scripts/`.
- Le nouveau script d'initialisation intègre toutes les corrections précédentes et les applique de manière organisée.
- Cette approche garantit que l'application est correctement configurée dès le départ et réduit considérablement le risque d'erreurs.
