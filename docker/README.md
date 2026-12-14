# Running SuiteCRM with Docker

## Development

```
docker compose up -d --build
```

Open http://localhost:8080. The source folder is mounted into the container,
so code changes show up without rebuilding. Database settings for the web
installer: host `db`, database, user and password `suitecrm`.

## Production (public server)

What the production setup does:

- **HTTPS** with Caddy, which gets and renews a Let's Encrypt certificate.
  Only ports 80 and 443 are published.
- **The database** is on an internal network: no published port, no internet.
- **Secrets** come from `.env`, which is never committed or copied into the image.
- **No installer on the web.** SuiteCRM installs itself from the command line
  on the first start; `install.php` and `install/` return 403.
- **Read-only code.** After installation the code belongs to root. Apache
  (www-data) can only write to `cache/`, `custom/`, `upload/` and the state
  volume, and PHP files in those folders cannot be run over HTTP.
- **No dev tools** (phpunit, codeception, composer) in the image; Apache and
  PHP versions are hidden; session cookies are `Secure`, `HttpOnly`, `SameSite`.
- **French language pack** downloaded at build time and checked against a
  pinned SHA-256 hash (`LANGPACK_URL` / `LANGPACK_SHA256` build args).
- **Cron**: a `cron` container runs `cron.php` every minute (scheduler,
  emails, workflows).

### First deployment

1. On the server, install Docker, then open ports 22, 80 and 443 only.
   Use SSH keys and disable password login.
2. Point your domain's DNS (A/AAAA record) at the server.
3. Copy the repository to the server, then:

   ```
   cp .env.prod.example .env
   chmod 600 .env
   # fill in every value; generate passwords with:
   openssl rand -base64 32 | tr -d '/+=' | cut -c1-32
   docker compose -f docker-compose.prod.yml up -d --build
   docker compose -f docker-compose.prod.yml logs -f app
   ```

   Wait for `SuiteCRM installed`, then open `https://<your domain>`.
4. Remove `SUITECRM_ADMIN_PASSWORD` from `.env`: it is only used once.

### Updating

```
git pull
docker compose -f docker-compose.prod.yml up -d --build
```

Config, uploads, customisations and the database live in volumes and survive
rebuilds. After an upgrade, run Admin → Repair → Quick Repair and Rebuild.

### Backups

```
./docker/prod/backup.sh /var/backups/suitecrm
```

Dumps the database and archives the `state`, `upload`, `custom` and
`aod_index` volumes, keeping 14 days. Run it nightly from the host's crontab
and copy the backups off the server.

### Where things are

| Volume      | Contents                                                     |
|-------------|--------------------------------------------------------------|
| `state`     | `config.php`, `config_override.php`, OAuth2 keys, `.htaccess`, logs |
| `upload`    | Attachments and documents                                    |
| `custom`    | Studio changes and extensions                                |
| `aod_index` | Search index                                                 |
| `cache`     | Generated files; safe to delete                              |
| `db_data`   | MariaDB data                                                 |

Logs: `docker compose -f docker-compose.prod.yml exec app ls /var/www/state/logs`

### Limits of a read-only install

Module Loader, Module Builder deploys and "Rebuild .htaccess" need to write to
the code and will fail. Add modules or language packs to the image instead
(see the `langpack` stage in the Dockerfile) and redeploy. Studio still
works: it writes to `custom/`.
