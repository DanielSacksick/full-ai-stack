#!/bin/bash
# Setup automatic secrets rotation via cron

echo "🕐 Setting up automatic secrets rotation..."

# Create cron job for secrets rotation
# Runs every 90 days at 2 AM
CRON_JOB="0 2 1 */3 * cd $(pwd) && ./scripts/rotate-supabase-secrets.sh >> /var/log/secrets-rotation.log 2>&1"

# Add to crontab
(crontab -l 2>/dev/null; echo "$CRON_JOB") | crontab -

echo "✅ Cron job added: Every 90 days at 2 AM"
echo "📄 Logs will be written to: /var/log/secrets-rotation.log"

# Create log file
sudo touch /var/log/secrets-rotation.log
sudo chmod 644 /var/log/secrets-rotation.log

echo "🔍 To view scheduled jobs: crontab -l"
echo "🗑️  To remove: crontab -e"
