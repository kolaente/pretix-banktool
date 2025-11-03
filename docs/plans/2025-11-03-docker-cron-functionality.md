# Docker Cron Functionality Implementation Plan

> **For Claude:** Use `${SUPERPOWERS_SKILLS_ROOT}/skills/collaboration/executing-plans/SKILL.md` to implement this plan task-by-task.

**Goal:** Add built-in cron scheduling to the Docker container for automatic bank transaction uploads

**Architecture:** Smart entrypoint script that auto-detects mode based on environment variables. If `CRON_SCHEDULE` is set, runs cron daemon with generated crontab. Otherwise, passes commands directly to pretix-banktool CLI (maintains backward compatibility).

**Tech Stack:** Bash, cron, Docker

---

## Task 1: Create Entrypoint Script

**Files:**
- Create: `docker-entrypoint.sh`

**Step 1: Create basic entrypoint script with mode detection**

Create `docker-entrypoint.sh`:

```bash
#!/bin/bash
set -e

# Color output for better visibility
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m' # No Color

# Default values
CONFIG_FILE="${CONFIG_FILE:-/config/config.cfg}"
UPLOAD_DAYS="${UPLOAD_DAYS:-1}"

# Function to log messages
log() {
    echo -e "${GREEN}[pretix-banktool]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[pretix-banktool WARNING]${NC} $1"
}

error() {
    echo -e "${RED}[pretix-banktool ERROR]${NC} $1"
}

# Function to validate cron schedule syntax
validate_cron_schedule() {
    local schedule="$1"
    # Basic validation: 5 fields separated by spaces
    local field_count=$(echo "$schedule" | awk '{print NF}')
    if [ "$field_count" -ne 5 ]; then
        error "Invalid CRON_SCHEDULE format. Expected 5 fields (minute hour day month weekday), got $field_count"
        error "Example: CRON_SCHEDULE='0 2 * * *' for daily at 2 AM"
        exit 1
    fi
}

# Function to check if config file exists and warn if not
check_config_file() {
    if [ ! -f "$CONFIG_FILE" ]; then
        warn "Config file ${CONFIG_FILE} not found."
        warn "Cron will run but uploads will fail until config is available."
        warn "Run 'docker run -it -v \$(pwd)/config:/config pretix-banktool setup' to create config."
    fi
}

# Check if we should run in cron daemon mode
if [ -n "$CRON_SCHEDULE" ]; then
    log "Starting in CRON DAEMON mode"
    log "Schedule: $CRON_SCHEDULE"
    log "Config: $CONFIG_FILE"
    log "Upload days: $UPLOAD_DAYS"

    # Validate schedule
    validate_cron_schedule "$CRON_SCHEDULE"

    # Check config file
    check_config_file

    # Generate crontab
    log "Generating crontab..."

    # Create cron job that logs to stdout/stderr of PID 1
    cat > /etc/cron.d/pretix-banktool << EOF
# pretix-banktool automated upload schedule
SHELL=/bin/bash
PATH=/usr/local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Run pretix-banktool upload on schedule
$CRON_SCHEDULE root pretix-banktool upload --days $UPLOAD_DAYS $CONFIG_FILE >> /proc/1/fd/1 2>> /proc/1/fd/2

# Empty line required at end of cron file
EOF

    # Set proper permissions
    chmod 0644 /etc/cron.d/pretix-banktool

    log "Crontab installed successfully"
    log "Starting cron daemon..."

    # Start cron in foreground
    exec cron -f
else
    # One-shot mode: pass all arguments to pretix-banktool
    log "Starting in ONE-SHOT mode"
    exec pretix-banktool "$@"
fi
```

**Step 2: Make script executable**

Run: `chmod +x docker-entrypoint.sh`

**Step 3: Verify script syntax**

Run: `bash -n docker-entrypoint.sh`
Expected: No output (syntax is valid)

**Step 4: Commit**

```bash
git add docker-entrypoint.sh
git commit -m "feat: add entrypoint script with cron mode detection"
```

---

## Task 2: Update Dockerfile

**Files:**
- Modify: `Dockerfile`

**Step 1: Add cron installation and entrypoint to Dockerfile**

Modify the Dockerfile. Replace the section after "Set working directory" and before "Copy project files":

Old:
```dockerfile
# Set working directory
WORKDIR /app

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Copy project files
```

New:
```dockerfile
# Set working directory
WORKDIR /app

# Set environment variables
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Install cron
RUN apt-get update && \
    apt-get install -y cron && \
    rm -rf /var/lib/apt/lists/*

# Copy entrypoint script
COPY docker-entrypoint.sh /docker-entrypoint.sh
RUN chmod +x /docker-entrypoint.sh

# Copy project files
```

**Step 2: Update ENTRYPOINT**

Replace:
```dockerfile
# Set the entrypoint to the CLI tool
ENTRYPOINT ["pretix-banktool"]
```

With:
```dockerfile
# Set the entrypoint to our custom script
ENTRYPOINT ["/docker-entrypoint.sh"]
```

**Step 3: Build Docker image to test**

Run: `docker build -t pretix-banktool:test .`
Expected: Build succeeds with no errors

**Step 4: Test one-shot mode (backward compatibility)**

Run: `docker run --rm pretix-banktool:test --help`
Expected: Shows pretix-banktool help message

**Step 5: Commit**

```bash
git add Dockerfile
git commit -m "feat: update Dockerfile for cron support"
```

---

## Task 3: Update docker-compose.yml

**Files:**
- Modify: `docker-compose.yml`

**Step 1: Add cron mode example to docker-compose.yml**

Read the current docker-compose.yml and add a new service for cron mode. Add after the existing service:

```yaml
  # Cron daemon mode - runs scheduled uploads automatically
  pretix-banktool-cron:
    build: .
    container_name: pretix-banktool-cron
    environment:
      # Cron schedule (5 fields: minute hour day month weekday)
      # Example: "0 2 * * *" = daily at 2 AM
      - CRON_SCHEDULE=0 2 * * *

      # Path to config file inside container
      - CONFIG_FILE=/config/config.cfg

      # Number of days of transactions to fetch
      - UPLOAD_DAYS=1

      # Optional: Set timezone for cron schedule
      - TZ=Europe/Berlin
    volumes:
      - ./config:/config
    restart: unless-stopped
```

**Step 2: Add comments to existing service**

Add a comment above the existing `pretix-banktool` service:

```yaml
  # One-shot mode - run commands manually
  pretix-banktool:
```

**Step 3: Test docker-compose build**

Run: `docker-compose build`
Expected: Both services build successfully

**Step 4: Commit**

```bash
git add docker-compose.yml
git commit -m "feat: add cron daemon service to docker-compose"
```

---

## Task 4: Update DOCKER.md Documentation

**Files:**
- Modify: `DOCKER.md`

**Step 1: Add new section for Cron Mode**

Add after the "Running Commands" section and before "Volume Mounting":

```markdown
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
```

**Step 2: Update "Automated Runs" section**

Replace the existing "Automated Runs" section with:

```markdown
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
```

**Step 3: Update Troubleshooting section**

Add to the end of the "Troubleshooting" section:

```markdown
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
```

**Step 4: Commit**

```bash
git add DOCKER.md
git commit -m "docs: add cron daemon mode documentation"
```

---

## Task 5: Add Example Configuration

**Files:**
- Create: `docker-compose.override.yml.example`

**Step 1: Create example override file**

Create `docker-compose.override.yml.example`:

```yaml
# Example docker-compose override file
# Copy to docker-compose.override.yml and customize for your setup
#
# Usage:
#   cp docker-compose.override.yml.example docker-compose.override.yml
#   # Edit docker-compose.override.yml with your settings
#   docker-compose up -d pretix-banktool-cron

version: '3.8'

services:
  pretix-banktool-cron:
    environment:
      # Your custom cron schedule
      - CRON_SCHEDULE=0 3 * * *  # 3 AM daily

      # Your config file location
      - CONFIG_FILE=/config/my-config.cfg

      # Days of transactions to fetch
      - UPLOAD_DAYS=1

      # Your timezone
      - TZ=Europe/Berlin
```

**Step 2: Update .gitignore to exclude override file**

Verify that `docker-compose.override.yml` is in `.gitignore`. If not, add it.

**Step 3: Commit**

```bash
git add docker-compose.override.yml.example .gitignore
git commit -m "docs: add docker-compose override example"
```

---

## Task 6: Test Complete Implementation

**Files:**
- All created/modified files

**Step 1: Build final image**

Run: `docker build -t pretix-banktool:cron-test .`
Expected: Build succeeds

**Step 2: Test one-shot mode (backward compatibility)**

Run: `docker run --rm pretix-banktool:cron-test --help`
Expected: Shows pretix-banktool help message with log prefix

**Step 3: Test cron mode with invalid schedule**

Run: `docker run --rm -e CRON_SCHEDULE="invalid" pretix-banktool:cron-test`
Expected: Error message about invalid schedule format, container exits

**Step 4: Test cron mode with valid schedule (short test)**

Run:
```bash
docker run --rm \
  -e CRON_SCHEDULE="* * * * *" \
  -e CONFIG_FILE=/config/test.cfg \
  pretix-banktool:cron-test
```

Expected:
- Log shows "Starting in CRON DAEMON mode"
- Warning about missing config file
- "Crontab installed successfully"
- "Starting cron daemon..."
- Container stays running

Press Ctrl+C after a few seconds to stop.

**Step 5: Verify crontab generation**

Run in one terminal:
```bash
docker run -d --name cron-test \
  -e CRON_SCHEDULE="0 2 * * *" \
  -e UPLOAD_DAYS=7 \
  pretix-banktool:cron-test
```

In another terminal:
```bash
docker exec cron-test cat /etc/cron.d/pretix-banktool
```

Expected: Crontab file contains schedule "0 2 * * *" and "UPLOAD_DAYS=7"

Cleanup:
```bash
docker stop cron-test
docker rm cron-test
```

**Step 6: Test docker-compose**

Run: `docker-compose build`
Expected: Builds successfully

Run: `docker-compose config`
Expected: Shows configuration with both services

**Step 7: Final commit**

```bash
git add -A
git commit -m "test: verify cron functionality"
```

---

## Summary

After completing all tasks, you will have:

1. ✅ Smart entrypoint script with auto-detection
2. ✅ Dockerfile with cron support
3. ✅ docker-compose.yml with cron service example
4. ✅ Comprehensive documentation in DOCKER.md
5. ✅ Example configuration file
6. ✅ Full backward compatibility (one-shot mode still works)

The implementation follows these principles:
- **DRY**: Reuses environment variables, single source of truth
- **YAGNI**: Only implements requested features, no extras
- **Backward compatibility**: Existing one-shot usage still works
- **Clear logging**: All output visible in docker logs
- **User-friendly**: Validates inputs, provides helpful error messages
