#!/bin/sh
# Backs up the production stack: a database dump plus the volumes holding
# config, OAuth keys, uploads and customisations.
#
# Run from the repository folder on the server, for example nightly from cron:
#   0 3 * * * cd /opt/suitecrm && ./docker/prod/backup.sh /var/backups/suitecrm
#
# Copy the resulting folder off the server: a backup on the same VPS does not
# survive losing the VPS.
set -eu

DEST=${1:?usage: backup.sh /path/to/backups (outside the repository)}
KEEP_DAYS=${KEEP_DAYS:-14}
STAMP=$(date +%Y%m%d-%H%M%S)
COMPOSE="docker compose -f docker-compose.prod.yml"
OUT="$DEST/$STAMP"

umask 077
mkdir -p "$OUT"

echo "Dumping database"
$COMPOSE exec -T db sh -c \
    'exec mariadb-dump --single-transaction --routines --triggers -uroot -p"$MARIADB_ROOT_PASSWORD" "$MARIADB_DATABASE"' \
    | gzip > "$OUT/database.sql.gz"

echo "Archiving volumes"
for vol in state upload custom aod_index; do
    docker run --rm -v "suitecrm-prod_$vol:/data:ro" -v "$(cd "$OUT" && pwd):/out" \
        alpine tar -czf "/out/$vol.tar.gz" -C /data .
done

echo "Removing backups older than $KEEP_DAYS days"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -mtime +"$KEEP_DAYS" -exec rm -rf {} +

echo "Backup written to $OUT"
