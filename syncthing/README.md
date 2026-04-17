# Syncthing config backup

Snapshot of `~/.local/state/syncthing/` from the office Debian machine.

**This directory contains a private key (`key.pem`) — keep the repo private.**

## Files

| File             | What it is                             | Critical?                                 |
|------------------|----------------------------------------|-------------------------------------------|
| `config.xml`     | Folders, devices, GUI, settings        | Yes — defines the whole setup             |
| `cert.pem`       | Device certificate (public)            | Yes — paired with `key.pem`               |
| `key.pem`        | Device private key                     | Yes — **device ID is derived from this**  |
| `https-cert.pem` | GUI TLS cert                           | No — regenerable                          |
| `https-key.pem`  | GUI TLS key                            | No — regenerable                          |

If `key.pem` is lost, Syncthing generates a new device identity and every peer
(NAS, phone, laptop, etc.) has to re-accept this machine as a new device.

Not backed up here:
- `index-v2/` — local database, auto-rebuilds on first scan.
- `syncthing.lock`, `syncthing.log`, `config.xml.v37`.

## Restore (manual)

```bash
systemctl --user stop syncthing 2>/dev/null || pkill -x syncthing
mkdir -p ~/.local/state/syncthing
cp cert.pem key.pem config.xml https-cert.pem https-key.pem ~/.local/state/syncthing/
chmod 600 ~/.local/state/syncthing/{key.pem,config.xml,https-key.pem}
chmod 644 ~/.local/state/syncthing/{cert.pem,https-cert.pem}
# then start syncthing again (autostart on next login, or run manually:
# /usr/bin/syncthing serve --no-browser --logfile=default & disown
```

Not part of the automated setup scripts — restore deliberately and only on a
machine that should *be* this device ID. Restoring onto a different host that
was already a separate Syncthing device will fork-merge the identity and
confuse peers.

## Refreshing the backup

```bash
cp ~/.local/state/syncthing/{cert.pem,key.pem,config.xml,https-cert.pem,https-key.pem} \
   ~/build/my-configs/syncthing/
```
