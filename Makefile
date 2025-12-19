# Define a consistent network name without prefixes
NETWORK=ai_services_network
ENV_SCRIPT=setup/generate-env.sh

.PHONY: up down restart create logs status reset reset-searxng env supabase-status test frontend-up frontend-down frontend-build refresh-env init clean metabase-up metabase-down metabase-logs metabase-status metabase-init metabase-restart help

## Display help information
help:
	@echo "========================================"
	@echo "   AI Stack - Makefile Commands"
	@echo "========================================"
	@echo ""
	@echo "🚀 Main Commands:"
	@echo "   make up              - Start the complete stack (PostgreSQL + Supabase + Main services)"
	@echo "   make down            - Stop all services"
	@echo "   make restart         - Restart all services"
	@echo "   make status          - Show running containers"
	@echo "   make logs            - View live logs"
	@echo ""
	@echo "🔐 Environment:"
	@echo "   make env             - Generate/regenerate .env file"
	@echo "   make refresh-env     - Full environment refresh (destructive)"
	@echo "   make init            - Initialize application"
	@echo ""
	@echo "📈 Metabase (Business Intelligence):"
	@echo "   make metabase-up     - Start Metabase service"
	@echo "   make metabase-down   - Stop Metabase service"
	@echo "   make metabase-restart - Restart Metabase"
	@echo "   make metabase-status - Show Metabase status and health"
	@echo "   make metabase-logs   - View Metabase logs"
	@echo "   make metabase-init   - Initialize Metabase database"
	@echo ""
	@echo "📊 Supabase:"
	@echo "   make supabase-status - Show Supabase services status"
	@echo ""
	@echo "🌐 Frontend:"
	@echo "   make frontend-up     - Build and start frontend"
	@echo "   make frontend-down   - Stop frontend"
	@echo "   make frontend-build  - Build frontend image"
	@echo ""
	@echo "🧪 Testing & Maintenance:"
	@echo "   make test            - Run health checks"
	@echo "   make clean           - Docker cleanup (interactive)"
	@echo "   make reset           - Complete reset (removes volumes)"
	@echo ""
	@echo "========================================"
	@echo "   Access Points:"
	@echo "========================================"
	@echo "   Metabase:      http://localhost:3003"
	@echo "   Supabase:      http://localhost:3002"
	@echo "   Open WebUI:    http://localhost:3000"
	@echo "   n8n:           http://localhost:5678"
	@echo "   Flowise:       http://localhost:3001"
	@echo ""

## Génère ou régénère le fichier .env proprement
env:
	@echo "🔐 (Re)génération du fichier .env..."
	@if [ -f $(ENV_SCRIPT) ]; then \
		chmod +x $(ENV_SCRIPT); \
		./$(ENV_SCRIPT); \
	else \
		echo "❌ Script $(ENV_SCRIPT) introuvable. Abandon."; \
		exit 1; \
	fi

## Lance la stack docker
up:
	@echo "🔌 Création du réseau Docker si nécessaire..."
	@if ! docker network ls | grep -q "$(NETWORK)"; then \
		docker network create $(NETWORK); \
		echo "✅ Réseau $(NETWORK) créé."; \
	else \
		echo "✅ Réseau $(NETWORK) déjà existant."; \
	fi
	@echo "💪 Démarrage du service PostgreSQL (db)..."
	docker compose --env-file .env -f docker-compose.supabase.yml --project-name local-package-v3 up -d db
	@echo "⏳ Attente pour que PostgreSQL (db) soit 'healthy'..."
	@timeout=90; \
	 while ! docker compose --env-file .env --project-name local-package-v3 -f docker-compose.supabase.yml exec db pg_isready -U postgres -q 2>/dev/null; do \
	   timeout=$$(($$timeout - 1)); \
	   if [ $$timeout -eq 0 ]; then \
	     echo "❌ PostgreSQL n'est pas devenu 'healthy' en 90 secondes."; \
	     docker logs postgres; \
	     exit 1; \
	   fi; \
	   sleep 1; \
	 done; \
	 echo "✅ PostgreSQL (db) est 'healthy'."
	@echo "💪 Démarrage des autres services Supabase et de la stack principale..."
	docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml -f docker-compose.supabase.yml up -d --build --remove-orphans
	@echo "🎉 Stack principale et Supabase (sauf db déjà démarré) en cours d'exécution."
	@echo "ℹ️ Pour démarrer le frontend (si nécessaire): make frontend-up"

## Arrête proprement tous les conteneurs
down:
	@echo "🔍 Recherche et arrêt des processus Caddy externes..."
	@if pgrep caddy > /dev/null; then \
		echo "🛑 Arrêt des processus Caddy externes trouvés..."; \
		sudo pkill caddy || true; \
		echo "✅ Processus Caddy externes arrêtés."; \
	else \
		echo "ℹ️ Aucun processus Caddy externe trouvé."; \
	fi
	@echo "🔴 Arrêt de tous les services (Principal, Supabase, Frontend)..."
	docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml -f docker-compose.supabase.yml down --remove-orphans
	@echo "✅ Stack complète arrêtée."

## Redémarre tous les services
restart: down up

## Initialise l'application avec le script d'initialisation
init:
	@echo "🚀 Vérification de l'initialisation de l'application..."
	@if [ -f initialize.py ]; then \
		python initialize.py; \
		echo "✅ Application initialisée avec succès."; \
	else \
		echo "⚠️ Script initialize.py non trouvé. Abandon."; \
		exit 1; \
	fi

## Régénère l'environnement et redémarre tous les services
refresh-env:
	@echo "🔄 Régénération de l'environnement et redémarrage des services..."
	@make down
	@make env
	@echo "💡 Vérification des réseaux Docker..."
	@if docker network ls | grep -q "$(NETWORK)"; then \
		docker network rm "$(NETWORK)" 2>/dev/null || true; \
		echo "💧 Réseau $(NETWORK) supprimé et sera recréé."; \
	fi
	@docker network create $(NETWORK) 2>/dev/null || true
	@echo "🔥 Suppression des volumes Supabase..."
	@docker volume rm supabase_db-config supabase_postgres-data 2>/dev/null || true
	@echo "🔥 Nettoyage des conteneurs orphelins..."
	@docker ps -a | grep 'supabase\|postgres' | awk '{print $$1}' | xargs -r docker rm -f
	@echo "💾 Initialisation de l'application..."
	@make init
	@echo "🎉 Environnement complètement rafraîchi et services redémarrés!"
	@echo "📃 Vérifiez l'état des services avec: make supabase-status"

## Construit et lance le frontend
frontend-up:
	@echo "🏗️ Construction et démarrage du frontend..."
	docker compose --env-file .env -f docker-compose.frontend.yml up -d --build --force-recreate
	@echo "✅ Frontend disponible sur http://localhost:${FRONTEND_PORT:-3030}"

## Arrête le frontend
frontend-down:
	@echo "🛑 Arrêt des conteneurs..."
	@docker compose stop

## Construit l'image Docker du frontend sans la lancer
frontend-build:
	@echo "🏗️ Construction de l'image Docker du frontend..."
	docker build -t frontend:latest ./frontend
	@echo "✅ Image frontend:latest construite."

## Démarre l'application avec vérification et initialisation complète si nécessaire
create:
	@echo "🚀 Lancement de l'application avec vérification initiale..."
	@make init
	@echo "✅ Vérification initiale terminée."
	@echo "🚀 Démarrage de la stack Docker complète..."
	@make up
	@echo "✅ Stack démarrée."
	@echo "ℹ️ Pour vérifier l'état des services Supabase: make supabase-status"
	@echo "ℹ️ Frontend disponible sur http://localhost:3030 (si démarré avec 'make frontend-up')"
	@echo "ℹ️ Supabase Studio disponible sur http://localhost:3002"

## Affiche les logs en live
logs:
	@echo "📜 Logs live de la stack..."
	docker compose logs -f

## Affiche les services en cours d'exécution
status:
	@echo "📦 Conteneurs actifs :"
	docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

## Affiche le statut des services Supabase
supabase-status:
	@echo "📊 Statut des services Supabase:"
	docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | grep supabase
	@echo ""
	@echo "🔍 Vérification de la connexion à la base de données:"
	docker exec postgres psql -U postgres -c "SELECT current_database(), current_user;"
	@echo ""
	@echo "🔍 Schémas disponibles:"
	docker exec postgres psql -U postgres -c "\dn"
	@echo ""
	@echo "ℹ️ Pour accéder à Supabase Studio: http://localhost:3002"

## Exécute les tests de santé de l'installation
test: ## Exécute les tests de santé de l'installation
	@echo "🧪 Exécution des tests de santé de l'installation..."
	@chmod +x ./scripts/tests/run-sanity-checks.sh
	@echo "🚀 Running script with bash..."
	@bash ./scripts/tests/run-sanity-checks.sh

## Stop + suppression complète (volumes, réseaux)
reset:
	@echo "💣 Suppression totale des volumes et du réseau..."
	docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml -f docker-compose.supabase.yml down --volumes --remove-orphans || true
	@echo "🔥 Suppression explicite des volumes PostgreSQL (sécurité supplémentaire)..."
	docker volume rm -f local-package-v3_postgres-data local-package-v3_db-config || true
	@if docker network ls | grep -q "$(NETWORK)"; then \
		echo "🧹 Suppression du réseau Docker '$(NETWORK)'..."; \
		docker network rm "$(NETWORK)"; \
	else \
		echo "ℹ️  Réseau '$(NETWORK)' non trouvé."; \
	fi
	@echo "✅ Stack nettoyée à 100%."

clean:
	@echo "🧼 Docker Cleanup SÉCURISÉ (SANS suppression de volumes)"
	@echo ""
	@echo "⚠️  ATTENTION: Cette commande ne supprime JAMAIS les volumes pour protéger vos données."
	@echo ""
	@echo "1. Conteneurs actifs :"
	@docker ps
	@echo ""
	@echo "2. Volumes orphelins (dangling) :"
	@docker volume ls -f dangling=true
	@echo ""
	@read -p "Supprimer UNIQUEMENT les volumes orphelins (dangling) ? (y/n) " confirm_vol; \
	if [ "$$confirm_vol" = "y" ]; then \
		echo "🗑️  Suppression des volumes orphelins..."; \
		docker volume prune -f; \
	fi
	@echo ""
	@read -p "Supprimer les images inutilisées et conteneurs arrêtés (SANS volumes) ? (y/n) " confirm_all; \
	if [ "$$confirm_all" = "y" ]; then \
		echo "🗑️  Nettoyage des images et conteneurs (volumes préservés)..."; \
		docker system prune -a -f; \
	fi
	@echo ""
	@echo "✅ Nettoyage terminé - Tous les volumes nommés sont préservés."
	@echo "ℹ️  Pour une suppression complète avec volumes, utilisez: make reset"

## ========================================
## METABASE - Business Intelligence
## ========================================

## Initialize Metabase database
metabase-init:
	@echo "🗄️  Initializing Metabase database..."
	@docker compose --env-file .env --project-name local-package-v3 -f docker-compose.supabase.yml exec db psql -U postgres -c "SELECT 'CREATE DATABASE metabase' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'metabase')\\gexec" 2>/dev/null || true
	@echo "✅ Metabase database ready"

## Start Metabase service
metabase-up: metabase-init
	@echo "🚀 Starting Metabase..."
	@docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml up -d metabase
	@echo "⏳ Waiting for Metabase to initialize (30-60 seconds on first start)..."
	@timeout=60; \
	 while [ $$timeout -gt 0 ]; do \
	   if docker compose --env-file .env --project-name local-package-v3 logs metabase 2>&1 | grep -q "Metabase Initialization COMPLETE"; then \
	     echo "✅ Metabase is ready!"; \
	     break; \
	   fi; \
	   timeout=$$(($$timeout - 1)); \
	   sleep 1; \
	 done; \
	 if [ $$timeout -eq 0 ]; then \
	   echo "⏳ Metabase is still initializing. Check logs with: make metabase-logs"; \
	 fi
	@echo ""
	@echo "📊 Metabase Access:"
	@echo "   • Local:  http://localhost:3003"
	@if grep -q "METABASE_HOSTNAME=" .env 2>/dev/null; then \
	   HOSTNAME=$$(grep "METABASE_HOSTNAME=" .env | cut -d'=' -f2); \
	   echo "   • Domain: https://$$HOSTNAME"; \
	 fi
	@echo ""
	@echo "ℹ️  First-time setup: Create admin account and add PostgreSQL database"
	@echo "    Host: postgres | Port: 5432 | Database: postgres | User: postgres"

## Stop Metabase service
metabase-down:
	@echo "🛑 Stopping Metabase..."
	@docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml stop metabase
	@echo "✅ Metabase stopped"

## Restart Metabase service
metabase-restart:
	@echo "🔄 Restarting Metabase..."
	@make metabase-down
	@make metabase-up

## Show Metabase logs
metabase-logs:
	@echo "📜 Metabase logs (Ctrl+C to exit):"
	@docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml logs -f metabase

## Show Metabase status
metabase-status:
	@echo "📊 Metabase Status:"
	@docker compose --env-file .env --project-name local-package-v3 ps metabase --format "table {{.Name}}\\t{{.Status}}\\t{{.Ports}}"
	@echo ""
	@echo "🔍 Health Check:"
	@if curl -sf http://localhost:3003/api/health > /dev/null 2>&1; then \
	   echo "   ✅ Metabase is healthy"; \
	 else \
	   echo "   ⚠️  Metabase health endpoint not responding"; \
	 fi
	@echo ""
	@echo "🗄️  Database Connection Test:"
	@docker compose --env-file .env --project-name local-package-v3 -f docker-compose.yml exec metabase nc -zv postgres 5432 2>&1 | grep -q "succeeded" && echo "   ✅ Can connect to PostgreSQL" || echo "   ⚠️  Cannot connect to PostgreSQL"
	@echo ""
	@echo "📊 Quick Commands:"
	@echo "   • View logs:    make metabase-logs"
	@echo "   • Restart:      make metabase-restart"
	@echo "   • Stop:         make metabase-down"