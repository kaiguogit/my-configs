# Syncthing over Cloudflare Tunnel (no relay, no global discovery)

Use case: sync between an office machine (no public IP, behind corporate NAT) and a
home NAS, without relying on Syncthing's public relay servers or global discovery.
The NAS already runs a `cloudflared` tunnel for other services.

## Why raw TCP through the tunnel doesn't "just work"

Cloudflare Tunnel's TCP support is **not** raw TCP passthrough. The traffic is
wrapped in HTTP/2 / WebSocket frames between the Cloudflare edge and the origin.
A browser can reach an HTTP app through the tunnel with no extra software, but a
raw-TCP app like Syncthing cannot — the client side also needs `cloudflared` to
unwrap the connection. So `tcp://syncthing.kaiguo.ca:20978` as a remote-device
address will always time out; the port in that URL is meaningless (Cloudflare
routes by hostname, not port).

Alternatives considered:
- **Cloudflare Spectrum** — does raw TCP on arbitrary ports, but paid.
- **Tailscale / WireGuard** — simpler if the office firewall allows it.
- **Cloudflare Tunnel + `cloudflared access tcp` on client** — what we used.

## Cloudflare dashboard (Zero Trust)

All done through the web portal.

### 1. Public Hostname / tunnel route

In the existing tunnel's **Public Hostnames**, add:

- **Subdomain**: `syncthing`
- **Domain**: `kaiguo.ca`
- **Service type**: `TCP`
- **URL**: `10.50.53.100:20978` — LAN address of the NAS, and whatever port
  Syncthing's sync protocol is listening on there (not the GUI port).

### 2. Service token

Access → Service Auth → Create Service Token. Save the Client ID and Client
Secret — the secret is shown only once.

### 3. Access application + policy

Access → Applications → Add → Self-hosted → hostname `syncthing.kaiguo.ca`.

Add a policy:
- **Action: `Service Auth`** (NOT `Allow`).
  - `Allow` expects an IdP identity and rejects service tokens, causing
    `cloudflared access tcp` on the client to fall back to interactive browser
    login and loop forever on "Waiting for login...". This was the main gotcha.
  - `Service Auth` skips the IdP flow entirely for token-authenticated requests.
- **Include → Service Auth → <your service token>**.

## Client side (office machine, Debian)

### 1. Install cloudflared

```bash
curl -L https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb -o /tmp/cloudflared.deb
sudo dpkg -i /tmp/cloudflared.deb
```

### 2. Store the token

`~/.config/cloudflared-syncthing.env` (chmod 600):

```
TOKEN_ID=<service-token-id>.access
TOKEN_SECRET=<service-token-secret>
```

### 3. Systemd user unit

`~/.config/systemd/user/cloudflared-syncthing.service`:

```ini
[Unit]
Description=Cloudflared TCP proxy for Syncthing
After=network-online.target
Wants=network-online.target

[Service]
EnvironmentFile=%h/.config/cloudflared-syncthing.env
ExecStart=/usr/bin/cloudflared access tcp --hostname syncthing.kaiguo.ca --url localhost:22001 --service-token-id ${TOKEN_ID} --service-token-secret ${TOKEN_SECRET}
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
```

Important: `--url localhost:22001`, not `22000`. Port 22001 is where cloudflared
opens the **local** listener on this machine. 22000 is in use by the local
Syncthing instance.

Enable:
```bash
systemctl --user daemon-reload
systemctl --user enable --now cloudflared-syncthing
loginctl enable-linger $USER   # keep running when logged out
```

### 4. Configure Syncthing

In the local Syncthing web UI, add the NAS as a remote device with address:

```
tcp://127.0.0.1:22001
```

## Verifying

```bash
# Listener is up
ss -tln | grep 22001

# End-to-end: the NAS's Syncthing cert should come back through the tunnel
openssl s_client -connect 127.0.0.1:22001 </dev/null 2>&1 | grep subject=
# expected: subject=O = Syncthing, OU = Automatically Generated, CN = syncthing

# Logs
sudo journalctl _SYSTEMD_USER_UNIT=cloudflared-syncthing.service -f
```

Healthy log line: `Start Websocket listener host=localhost:22001`, with no
"Waiting for login..." messages. If you see browser-login URLs being emitted,
the service token isn't being accepted — re-check the policy action is
`Service Auth`.

## Security notes

- Syncthing's own TLS + device-ID pinning still protects the actual sync
  traffic. The service token is belt-and-suspenders so the tunnel isn't open
  to the whole internet.
- The token secret lives in `~/.config/cloudflared-syncthing.env` with 0600.
  If you rotate it, update that file and `systemctl --user restart
  cloudflared-syncthing`.

## Lesson learned: permissions 0000 on synced folders

Symptom after first sync: every directory and file that Syncthing created under
the shared folder had mode `0000` (`d---------` / `----------`), ownership was
correct (`kguo:domain users`), but nothing — not even the owner — could read or
enter them. The top-level folder and Syncthing's own `.stfolder` were fine.

Cause: the NAS-side Syncthing reported mode `0` for the files (likely because
the folder is on a filesystem / container that doesn't carry Unix mode bits —
SMB share, exFAT/NTFS, or Syncthing running under a different UID in a
container). With **Ignore Permissions** *off* on the client, Syncthing
dutifully applied mode 0 locally.

Fix:

1. In the Syncthing web UI → the folder → **Edit → Advanced tab → check
   "Ignore Permissions"** → Save. Do this **before** the next scan, or it will
   re-apply 0000.
2. Repair the existing tree:
   ```bash
   chmod -R u+rwX,g+rX,o+rX /path/to/folder
   ```
   (Capital `X` sets execute only on directories, not on regular files — right
   behaviour for photos/videos.)

How to spot this next time: `ls -l` on the parent shows normal `drwxr-xr-x` but
`ls -l <subdir>` shows `d---------`. Use `stat -c '%a %n' <path>` to see the
octal mode directly — `0` is the giveaway.
