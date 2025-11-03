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
    # Validate that fields contain only valid cron syntax characters
    if ! echo "$schedule" | grep -qE '^[0-9*/,-]+ +[0-9*/,-]+ +[0-9*/,-]+ +[0-9*/,-]+ +[0-9*/,-]+$'; then
        error "Invalid CRON_SCHEDULE syntax. Fields must contain only numbers, *, /, , and -"
        error "Example: CRON_SCHEDULE='0 2 * * *' for daily at 2 AM"
        exit 1
    fi
}

# Function to check if config file exists and warn if not
check_config_file() {
    if [ ! -f "$CONFIG_FILE" ]; then
        warn "Config file ${CONFIG_FILE} not found."
        warn "Cron will run but uploads will fail until config is available."
        warn "Run 'docker run -it -v \"\$(pwd)/config:/config\" pretix-banktool setup' to create config."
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
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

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
