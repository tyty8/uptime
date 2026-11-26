# uptime

Checks crm, proyectos and clientes at lumenssur.com every 5 minutes from GitHub Actions.

- With the `HEALTH_URL` secret set, it also reads the server's own checks (containers, failed emails, disk, memory, backup age), published by `worklenz-health.timer`.
- A failure is retried once after 60 seconds.
- A persistent failure opens one issue labelled `outage`. GitHub emails the repository owner.
- The same issue gets a comment when the set of failing checks changes, and is closed when everything passes again.

Run it now: Actions > uptime > Run workflow. Tick "simulate failure" to test the alert email, then run it once more without it to close the issue. Run the checks locally: `bash check.sh`.
