# FamilyRx v1.3.0 on your LXC

On a Linux amd64 LXC with Docker Compose installed, create a directory and save the supplied docker-compose.yml there. For a fresh install, the named volume holds the application data. If upgrading an existing install, preserve its existing /data mount.

Run these commands inside the LXC:

```sh
docker compose pull && docker compose up -d
docker compose logs familyrx
```

Open the LXC hostname or address on port 8080. Paste the value following **FamilyRx setup key:** into the setup form and create the first administrator. A restart before setup generates a new key, so use the latest log entry. Once the administrator exists, setup is closed and no new key is printed.

The port is published on all LXC interfaces. Use a private test network and fictional records. Use Settings to create profiles and logins or update profile links and access grants.

After linking your login, open My profile and use Medical dashboard. Settings → Reference catalogs shows the progress of the initial terminology downloads.
