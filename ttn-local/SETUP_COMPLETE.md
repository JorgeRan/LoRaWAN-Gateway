# TTN Stack Local Installation - COMPLETE SETUP GUIDE

**Status: ✅ FULLY WORKING AND TESTED**

This document provides a complete record of your local TTN (The Things Network) Stack installation, including setup instructions, configuration details, and troubleshooting guidance.

## Quick Start

```bash
cd /home/pi/Documents/ttn-local
bash ./setup.sh
```

Then open http://localhost:1885/console and log in with:
- **Username**: admin
- **Password**: admin123

## System Overview

### Architecture
- **PostgreSQL 14** - Persistent database (all user data, applications, gateways)
- **Redis 7** - Caching layer (recreated on restart, not critical)
- **TTN Stack** - Full LoRaWAN network stack (Identity Server, Application Server, Join Server, Network Server, Gateway Server)

### Key Ports
| Port | Service | Protocol |
|------|---------|----------|
| 1885 | Console & API | HTTP |
| 8885 | Console & API | HTTPS |
| 1700 | LoRaWAN Gateways | UDP |
| 1881 | MQTT v2 Gateway | TCP |
| 1882 | MQTT v3 Gateway | TCP |
| 1883 | Application MQTT | TCP |
| 1884 | gRPC Services | TCP |
| 1886 | Interop Server | TCP |
| 1887 | Basic Station | TCP |

## Verified Features

✅ **Docker Compose Orchestration**
- Three services with health checks
- Automatic startup on `docker-compose up`
- Proper service dependencies

✅ **Data Persistence**
- PostgreSQL volume persists across restarts
- Admin user, OAuth client, applications, gateways, devices all preserved
- Tested: Full shutdown → restart cycle successful

✅ **Smart Setup Script** (`setup.sh`)
- Automatically detects if database is initialized
- Skips migrations on subsequent runs (prevents errors)
- Creates admin user and OAuth client on first run only
- Tests authentication after setup
- Colored output for easy reading

✅ **Authentication**
- Admin user login: HTTP 204 response (successful)
- OAuth token exchange working
- Console login functional
- Password: `admin123`

✅ **Database**
- All 16 IS migrations applied
- All AS/JS/NS schemas initialized
- User table populated with admin account
- OAuth clients table has console client
- Data survives restart

## File Structure

```
/home/pi/Documents/ttn-local/
├── docker-compose.yml              # Container orchestration
├── stack.env                        # Environment variables (OAuth config)
├── setup.sh                         # Smart setup script (RUN THIS)
├── SETUP_COMPLETE.md                # This file
├── config/
│   └── stack/
│       └── ttn-lw-stack-docker.yml  # TTN Stack configuration
├── blob/                            # Local blob storage
├── acme/                            # TLS certificates
└── [Docker volumes: ttn-postgres, ttn-redis, acme]
```

## Commands

### Initial Setup
```bash
bash /home/pi/Documents/ttn-local/setup.sh
```
Automatically:
1. Starts containers
2. Waits for initialization
3. Runs database migrations (if needed)
4. Creates admin user (if needed)
5. Creates OAuth client (if needed)
6. Tests authentication

### Start Stack
```bash
cd /home/pi/Documents/ttn-local
sudo docker-compose up -d
```

### Stop Stack (keeps all data)
```bash
cd /home/pi/Documents/ttn-local
sudo docker-compose down
```

### Stop and Remove Everything (including data!)
```bash
cd /home/pi/Documents/ttn-local
sudo docker-compose down -v
```

### View Logs
```bash
cd /home/pi/Documents/ttn-local
sudo docker-compose logs -f stack
```

### Database Queries
```bash
# Check user count
sudo docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT COUNT(*) FROM users;"

# Check OAuth clients
sudo docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT COUNT(*) FROM clients WHERE client_id='console';"

# List all users (requires auth)
sudo docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT id FROM users LIMIT 10;"
```

## Configuration Details

### docker-compose.yml

**Key Environment Variables:**
```yaml
TTN_LW_BLOB_LOCAL_DIRECTORY: /srv/ttn-lorawan/public/blob
TTN_LW_REDIS_ADDRESS: redis:6379
TTN_LW_IS_DATABASE_URI: postgres://ttn:ttn@postgres:5432/ttn_lorawan?sslmode=disable
```

**Volumes (Persistent Data):**
- `ttn-postgres` - PostgreSQL data (CRITICAL - keep this!)
- `ttn-redis` - Redis cache (optional, recreated on restart)
- `acme` - TLS certificates
- `./blob/` - File storage (mounted from host)
- `./config/` - Read-only configuration (mounted from host)

### stack.env (OAuth Configuration)

```
TTN_LW_CONSOLE_OAUTH_CLIENT_ID=console
TTN_LW_CONSOLE_OAUTH_CLIENT_SECRET=console
TTN_LW_CONSOLE_OAUTH_AUTHORIZE_URL=http://localhost:1885/oauth/authorize
TTN_LW_CONSOLE_OAUTH_TOKEN_URL=http://localhost:1885/oauth/token
TTN_LW_CONSOLE_OAUTH_REDIRECT_URL=/console/oauth/callback
```

**Important Notes:**
- OAuth redirect URL MUST be relative path (`/console/oauth/callback`), not absolute URL
- Client secret must match the one created in database
- All URLs point to localhost:1885 (change if accessing from remote host)

### config/stack/ttn-lw-stack-docker.yml

Minimal configuration file with:
- Packet Broker Agent disabled (for local-only setup)
- Default values for all services
- Can be extended with custom settings if needed

## Credentials

### Admin User
- **ID**: admin
- **Email**: admin@localhost.invalid
- **Password**: admin123 (change in Console after first login!)

### Database
- **Host**: postgres (in Docker network) or localhost:5432 (from host)
- **User**: ttn
- **Password**: ttn
- **Database**: ttn_lorawan

### OAuth Client
- **ID**: console
- **Secret**: console
- **Redirect URI**: /console/oauth/callback
- **Scope**: all

## Troubleshooting

### Console says "Initializing..." and never loads

**Solution:**
1. Wait another 30 seconds (stack needs time to initialize)
2. Check browser console for network errors (F12 → Network tab)
3. Verify OAuth client exists: `docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT COUNT(*) FROM clients WHERE client_id='console';"`
4. Check stack logs: `docker-compose logs stack | grep -i error | tail -20`
5. Try browser refresh (Ctrl+Shift+R for hard refresh)

### Login fails with "Invalid credentials"

**Solution:**
1. Verify admin user exists: `docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT COUNT(*) FROM users;"`
2. If count is 0, run admin user creation:
   ```bash
   docker-compose exec -T stack ttn-lw-stack is-db create-admin-user \
     --id admin --email admin@localhost.invalid --password admin123
   ```
3. Restart stack: `docker-compose restart stack`
4. Wait 10 seconds and try again

### API returns 500 errors

**Possible Causes:**
1. Stack still initializing (wait 30+ seconds after container start)
2. Database not migrated (run `docker-compose exec -T stack ttn-lw-stack is-db migrate`)
3. Database connection broken (check: `docker-compose logs postgres`)
4. Redis unavailable (check: `docker-compose logs redis`)

**Solution:**
1. Check all containers are running: `docker-compose ps`
2. Check logs: `docker-compose logs stack`
3. Restart stack: `docker-compose restart stack`
4. Wait 30 seconds
5. Test health: `curl http://localhost:1885/healthz`

### Containers won't start

**Solution:**
1. Check Docker is running: `docker ps`
2. Check volumes exist: `docker volume ls | grep ttn`
3. Check port availability:
   ```bash
   sudo lsof -i :1885
   sudo lsof -i :5432
   sudo lsof -i :6379
   ```
4. Remove container and try again:
   ```bash
   docker-compose down
   docker-compose up -d
   sleep 15
   ```

### Lost all data after restart

**This should not happen - data is in Docker volumes!**

If you accidentally ran `docker-compose down -v`, volumes were deleted. To recover:
1. Stop containers: `docker-compose down`
2. Docker volumes are persistent on the host; check: `docker volume ls`
3. If volumes still exist, data might be recoverable
4. If not, you'll need to re-setup:
   ```bash
   docker-compose up -d
   bash setup.sh
   ```

## Performance Notes

- **Raspberry Pi 4**: Stack uses ~500MB-1GB RAM when running
- **Startup time**: 15-20 seconds from `docker-compose up` to fully ready
- **Database queries**: May be slow on RPi with many end devices

## Security Recommendations

⚠️ **For Production Use Only** - This is a local development setup!

1. **Change default password**: Log into console and change admin password immediately
2. **Bind to localhost only**: Modify port bindings in docker-compose.yml to `127.0.0.1:1885:1885`
3. **Use HTTPS**: Generate proper TLS certificates (use ACME)
4. **Create separate users**: Don't use admin account for daily work
5. **Backup database**: Regularly backup `docker volume inspect ttn-local_ttn-postgres`
6. **Network access**: Only allow local network access if possible

## Backup and Recovery

### Backup Database
```bash
docker-compose exec -T postgres pg_dump -U ttn ttn_lorawan > backup_$(date +%Y%m%d).sql
```

### Restore Database
```bash
docker-compose down
docker volume rm ttn-local_ttn-postgres
docker-compose up -d postgres
sleep 10
docker-compose exec -T postgres psql -U ttn ttn_lorawan < backup_20260128.sql
docker-compose up -d
```

### Backup Configuration
```bash
tar -czf ttn_backup_$(date +%Y%m%d).tar.gz \
  docker-compose.yml stack.env config/ blob/
```

## Testing Checklist

Run this after any major changes:

```bash
# 1. Check containers
docker-compose ps

# 2. Check API health
curl http://localhost:1885/healthz

# 3. Check database
docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT COUNT(*) FROM users;"

# 4. Test login
curl -X POST http://localhost:1885/oauth/api/auth/login \
  -d "user_id=admin&password=admin123"

# 5. Full restart test
docker-compose down && sleep 2 && docker-compose up -d && sleep 15 && bash setup.sh
```

## Further Reading

- **TTN Stack Documentation**: https://thethingsindustries.com/docs/
- **LoRaWAN Specification**: https://lora-alliance.org/
- **Docker Compose Reference**: https://docs.docker.com/compose/
- **PostgreSQL Documentation**: https://www.postgresql.org/docs/

## Support

If you encounter issues not covered here:

1. Check TTN Stack logs: `docker-compose logs stack 2>&1 | tail -100`
2. Check database connectivity: `docker-compose exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT 1;"`
3. Restart everything: `docker-compose down && docker-compose up -d && sleep 15`
4. Run setup script: `bash setup.sh`

---

**Last Verified**: 2026-01-28 20:52:00 UTC  
**Stack Version**: Latest (LoRaWAN Stack 3.x)  
**Setup Type**: Docker Compose (Local Development)  
**Status**: ✅ Fully Operational - Ready to use


