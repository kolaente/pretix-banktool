# Docker Usage Guide

This document describes how to use the pretix-banktool with Docker.

## Building the Image

Build the Docker image from the project root:

```bash
docker build -t pretix-banktool:latest .
```

Or use docker-compose:

```bash
docker-compose build
```

## Running Commands

The Docker container is configured with the `pretix-banktool` CLI as its entrypoint. You can run any command by passing it as arguments.

### Using Docker directly

**Show help:**
```bash
docker run --rm pretix-banktool:latest --help
```

**Setup (initial configuration):**
```bash
docker run --rm -it -v $(pwd)/config:/config pretix-banktool:latest setup
```

Follow the prompts to configure your banking credentials and pretix API details. The configuration will be saved to `./config/` on your host machine.

**Test connection:**
```bash
docker run --rm -v $(pwd)/config:/config pretix-banktool:latest test /config/config.cfg
```

**Upload transactions:**
```bash
docker run --rm -v $(pwd)/config:/config pretix-banktool:latest upload --days 30 /config/config.cfg
```

### Using docker-compose

**Setup:**
```bash
docker-compose run --rm pretix-banktool setup
```

**Test connection:**
```bash
docker-compose run --rm pretix-banktool test /config/config.cfg
```

**Upload transactions:**
```bash
docker-compose run --rm pretix-banktool upload --days 30 /config/config.cfg
```

## Cron Daemon Mode

The container can run as a persistent daemon that automatically uploads transactions on a schedule.

### Environment Variables

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `CRON_SCHEDULE` | Yes* | - | Cron schedule (5 fields: minute hour day month weekday) |
| `CONFIG_FILE` | No | `/config/config.cfg` | Path to config file inside container |
| `UPLOAD_DAYS` | No | `1` | Number of days of transactions to fetch |
| `TZ` | No | `UTC` | Timezone for cron schedule |

*Required for cron daemon mode. If not set, container runs in one-shot mode.

### Mode Detection

The container automatically detects which mode to run:

- **Cron Daemon Mode**: If `CRON_SCHEDULE` is set, container starts cron daemon and runs scheduled uploads
- **One-Shot Mode**: If `CRON_SCHEDULE` is not set, container runs the command you provide (backward compatible)

### Using Docker directly

**Start cron daemon (daily at 2 AM):**
```bash
docker run -d \
  --name pretix-banktool-cron \
  -e CRON_SCHEDULE="0 2 * * *" \
  -e CONFIG_FILE=/config/config.cfg \
  -e UPLOAD_DAYS=1 \
  -e TZ=Europe/Berlin \
  -v $(pwd)/config:/config \
  pretix-banktool:latest
```

**View logs:**
```bash
docker logs -f pretix-banktool-cron
```

**Stop daemon:**
```bash
docker stop pretix-banktool-cron
docker rm pretix-banktool-cron
```

### Using docker-compose

The `docker-compose.yml` includes a `pretix-banktool-cron` service pre-configured for daemon mode.

**Start cron daemon:**
```bash
docker-compose up -d pretix-banktool-cron
```

**View logs:**
```bash
docker-compose logs -f pretix-banktool-cron
```

**Stop daemon:**
```bash
docker-compose down
```

**Customize schedule:**

Edit `docker-compose.yml` and change the `CRON_SCHEDULE` value:

```yaml
environment:
  - CRON_SCHEDULE=0 */6 * * *  # Every 6 hours
```

### Common Cron Schedules

| Schedule | Description |
|----------|-------------|
| `0 2 * * *` | Daily at 2:00 AM |
| `0 */6 * * *` | Every 6 hours |
| `0 0 * * 0` | Weekly on Sunday at midnight |
| `30 1 * * *` | Daily at 1:30 AM |
| `*/15 * * * *` | Every 15 minutes |

### Timezone Handling

By default, cron runs in UTC. Set the `TZ` environment variable to use a different timezone:

```bash
-e TZ=America/New_York
-e TZ=Europe/Berlin
-e TZ=Asia/Tokyo
```

The schedule will be interpreted in the specified timezone.

## Volume Mounting

The container uses `/config` as the default directory for configuration files. Mount a local directory to persist your configuration:

```bash
-v $(pwd)/config:/config
```

With docker-compose, this is already configured in the `docker-compose.yml` file.

## Security Notes

**IMPORTANT:** The pretix-banktool currently stores banking PINs in plain text in the configuration file. Follow these security best practices:

1. Use a read-only banking login when possible
2. Enable strong two-factor authentication for transactions
3. Protect the config directory with appropriate file permissions:
   ```bash
   chmod 700 config/
   chmod 600 config/*.cfg
   ```
4. Never commit config files to version control
5. Consider using Docker secrets for production deployments

## Automated Runs

### Option 1: Built-in Cron (Recommended)

Use the built-in cron daemon mode (see **Cron Daemon Mode** section above). This keeps everything containerized and doesn't require host-level cron.

### Option 2: Host Cron

Alternatively, use host-level cron to trigger one-shot runs:

```bash
# Example crontab entry to run daily at 2 AM
0 2 * * * cd /path/to/pretix-banktool && docker-compose run --rm pretix-banktool upload --days 1 /config/config.cfg
```

**Comparison:**

| Approach | Pros | Cons |
|----------|------|------|
| Built-in cron | Fully containerized, logs in docker logs, easy to manage | One more container to run |
| Host cron | Simple, uses existing cron setup | Requires host access, logs separate from container |

## Troubleshooting

**Permission issues:**
If you encounter permission issues with the config directory, ensure it's writable:
```bash
mkdir -p config
chmod 700 config
```

**Connection errors:**
If you have connection issues to your bank or pretix server, verify:
- Network connectivity from the container
- Correct credentials in the config file
- Firewall rules allow outbound connections

**Interactive setup not working:**
Make sure to use the `-it` flags for interactive commands:
```bash
docker run --rm -it -v $(pwd)/config:/config pretix-banktool:latest setup
```

**Cron not running:**
Check the logs for error messages:
```bash
docker logs pretix-banktool-cron
```

Common issues:
- Invalid `CRON_SCHEDULE` format (must be 5 fields)
- Missing config file (check volume mount)
- Wrong timezone (check `TZ` environment variable)

**Verify cron schedule:**
```bash
docker exec pretix-banktool-cron cat /etc/cron.d/pretix-banktool
```

**Test upload manually in running container:**
```bash
docker exec pretix-banktool-cron pretix-banktool upload --days 1 /config/config.cfg
```
