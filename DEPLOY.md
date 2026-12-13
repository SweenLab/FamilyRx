# Deploy FamilyRx v1.0.0 on the test LXC

This first runnable release supports first-admin setup, sign-in/out, creating and listing profiles, and SQLite persistence. Use fictional records. Medical sections, standard-user grants, TOTP, recovery, backups, catalogs, summaries and the remaining specification workflows are future work. Keep the LXC private. The published image targets Linux amd64 (x86_64).

## 1. Prepare the LXC

Inside your existing LXC, check `uname -m`, `docker info` and `docker compose version`. Use a working Docker Engine with Compose v2, a local filesystem, and an account authorized to run Docker. The example commands assume a root shell inside the LXC. If Docker cannot start, check that Docker nesting is supported by your unprivileged LXC before continuing.

Download docker-compose.yml from this release and copy it to /opt/familyrx/docker-compose.yml on the LXC. All Docker commands below run on the LXC.

~~~sh
install -d -m 700 /opt/familyrx
cd /opt/familyrx
install -d -m 700 -o 10001 -g 10001 data
# First setup only. Preserve an existing .env on subsequent starts.
( umask 077; set -C; echo "FAMILYRX_SETUP_KEY=$(openssl rand -hex 32)" > .env )
~~~

## 2. Pull the image and start

For a private package, use a GitHub account with read access to the package and a classic personal access token with read:packages. Enter the token at Docker’s password prompt. Keep it out of the Compose file.

~~~sh
docker login ghcr.io -u YOUR_GITHUB_USERNAME
docker compose pull
docker compose up -d --wait
docker compose ps
curl -fsS http://127.0.0.1:8080/api/v1/health
~~~

Expect a healthy container and {"status":"ok"}. For startup problems, inspect `docker compose logs --tail=80 familyrx`. A data permission error normally means the mounted directory is not writable by UID 10001 inside the LXC.

## 3. Open the private app

On your Mac or other workstation open an SSH tunnel, replacing USER and LXC_HOST with your SSH login and LXC address. This forwards a browser connection only. The application and database run on the LXC.

~~~sh
ssh -N -L 127.0.0.1:18080:127.0.0.1:8080 USER@LXC_HOST
~~~

Keep that session open. Visit http://localhost:18080 on the workstation (use localhost exactly). The default Compose file binds the app only to LXC loopback. On first visit, read the generated setup key from /opt/familyrx/.env in your private LXC terminal. Enter it in the setup form, choose an administrator username and a password of at least 12 characters, then sign in. The wizard closes once the administrator exists. Store the password securely. This release has no password reset workflow.

## 4. Verify persistence

Create a fictional profile. On the LXC, from /opt/familyrx, run:

~~~sh
docker compose down
docker compose up -d --wait
~~~

Reload the app or sign in again. The fictional profile should still be listed. Keep the data directory and .env when replacing containers. To stop the test, use `docker compose down`. For private HTTPS reverse proxy access, keep the upstream private, terminate TLS and set FAMILYRX_ORIGIN to the exact external HTTPS origin before recreating the container.
