# Terminal & SSH (OpenSSH edge)

Kopi af Home Assistants officielle [Terminal & SSH](https://github.com/home-assistant/app-ssh)-tilføjelse
(upstream commit `5296b43`), hvor OpenSSH opgraderes til den nyeste version fra Alpine **edge**
(p.t. OpenSSH 10.6p2). Desuden er der tilføjet planlagt **git-sync af `/config`** (options `git_sync_enabled`/`git_sync_schedule`, se
`ssh_edge/DOCS.md`): crond committer og pusher ændringer hver nat og stopper med en notifikation i Home Assistant,
hvis ændringerne ligner hemmeligheder. Alt andet er uændret.

Tilføjelsen bygges lokalt på Home Assistant (intet færdigt image).

## Installation
Indstillinger → Tilføjelser → Butik → ⋮ → Repositories → tilføj `https://github.com/tvup/ha-app-ssh-edge`.

Kan ikke køre samtidig med den originale Terminal & SSH (begge bruger port 22).

## Opdatering
Sker automatisk. GitHub Action'en `Automatisk opdatering` kører hver nat og
1. henter base-image og HA CLI-version fra upstream `home-assistant/app-ssh`,
2. bygger imaget på aarch64 (nyeste OpenSSH fra edge og nyeste stable-pakker),
3. skriver alle pakkeversioner til `ssh_edge/packages.lock`,
4. hæver `version` i `ssh_edge/config.yaml` og committer, hvis noget er ændret.

Home Assistant ser så en ny version og installerer den selv, når automatisk opdatering er slået til
på tilføjelsen. Fejler buildet, committes intet, og GitHub sender en mail.

Versionsformat: `<OpenSSH major.minor>.0-edge.<n>`; `n` starter forfra, når OpenSSH skifter version.

Licens: Apache 2.0 (som upstream).
