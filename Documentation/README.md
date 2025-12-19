# 🧠 Local AI Stack — Sovereign Dev Environment

Bienvenue dans ton environnement local ultra-modulaire, orienté IA, markdown et automatisation.

---

## 📦 Stack intégrée

| Service        | Description                                  | Port           |
|----------------|----------------------------------------------|----------------|
| `n8n`          | Automatisation de workflows                  | `http://n8n.localhost` or `:5678` |
| `flowise`      | Interface agents IA                          | `http://flowise.localhost` or `:3001` |
| `open-webui`   | Interface chat LLMs (Ollama, etc.)           | `:3000`        |
| `supabase`     | Base de données + REST + UI                  | `:5432`, `studio:8000`, `rest:8003` |
| `qdrant`       | Vector DB pour RAG                           | `:6333`        |
| `caddy`        | Reverse proxy & SSL (en local ou prod)       | `:80 / :443`   |

---

## 🚀 Installation (Linux/Mac)

1. **Installe les dépendances :**

```bash
chmod +x install.sh
./install.sh
Ajoute les noms de domaine locaux (si pas déjà fait) :

```bash
sudo bash examples/setup-hosts.example.sh
```

## 🛠️ Utilisation

make create	Démarre toute la stack
make down	Stoppe tous les conteneurs
make hard-stop	Supprime conteneurs, volumes, réseau
make logs	Affiche les logs
make status	Affiche les conteneurs actifs

## 📚 Documentation interne
Les fichiers .md sont stockés dans Documentation/ :

GUIDE.md : guides techniques

PLANNING.md : roadmap et jalons

TASK.md : tâches en cours

README.md : ce fichier

## ⚙️ Configuration avancée

🔒 Variables d'environnement (.env)
POSTGRES_PASSWORD=superstrongpassword123
N8N_ENCRYPTION_KEY=...
N8N_USER_MANAGEMENT_JWT_SECRET=...

🔀 Caddy
Voir Caddyfile ou examples/Caddyfile.example pour adapter les noms de domaine.

## 💡 Extensions possibles

Ajouter un frontend React/Svelte

Synchronisation markdown → Qdrant

Intégration HuggingFace / Langchain

Déploiement cloud avec le même docker-compose.yml

🧠 Auteur
Daniel S. @ LuteceIA
Crafted with help from ChatGPT 🔨🤖🔧