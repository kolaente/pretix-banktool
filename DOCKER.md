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

To run the tool on a schedule (e.g., daily uploads), you can use a cron job:

```bash
# Example crontab entry to run daily at 2 AM
0 2 * * * cd /path/to/pretix-banktool && docker-compose run --rm pretix-banktool upload --days 1 /config/config.cfg
```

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
