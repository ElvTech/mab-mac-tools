# mab-mac-tools

[![tests](https://github.com/ElvTech/mab-mac-tools/actions/workflows/tests.yml/badge.svg)](https://github.com/ElvTech/mab-mac-tools/actions/workflows/tests.yml)
![Bash](https://img.shields.io/badge/Bash-4%2B-1d1d1f?logo=gnubash&logoColor=white)
![FreeRADIUS](https://img.shields.io/badge/FreeRADIUS-MAB-0071e3)

**Préparer en quelques secondes les adresses MAC des équipements qui ne savent pas faire de 802.1X** (imprimantes, téléphones IP, badgeuses…) pour les authentifier en **MAB** (*MAC Authentication Bypass*) sur FreeRADIUS.

```text
$ ./mab-import.sh exemples/equipements.csv
ligne 7 : doublon de la ligne 3 (00005e005301), ignoré
ligne 8 : 01005e0000fb est une adresse multicast/broadcast, rejetée
ligne 9 : 02005e102030 est une adresse locale (MAC aléatoire ?), à vérifier
ligne 10 : format invalide « 00:00:5e:00:53 »
# Généré par mab-import 1.0.0 — 5 équipement(s) en MAB
# Imprimante accueil
00005e005301	Cleartext-Password := "00005e005301"
# Téléphone IP salle de réunion
00005e005302	Cleartext-Password := "00005e005302"
…
bilan : 5 acceptée(s), 2 rejetée(s), 1 doublon(s), 1 à vérifier
```

## Pourquoi

Pendant mon stage à la DSI d'un groupe de 1 200 collaborateurs, j'ai déployé l'authentification **802.1X** sur le réseau. Les PC s'authentifient par certificat machine, mais plus de **400 téléphones IP** et les imprimantes ne savent pas le faire : ils passent par le MAB, c'est-à-dire que le switch envoie leur adresse MAC au serveur RADIUS.

Les adresses venaient de plusieurs exports (tableur, contrôleur réseau, supervision), chacun avec son propre format : `AA-BB-CC…`, `aa:bb:cc…`, `aabb.ccdd.eeff`. Une seule faute de frappe, et un téléphone ne se connecte plus. J'ai donc écrit un script pour tout normaliser et tout vérifier avant l'import.

> Cette version publique est **réécrite de zéro** : elle ne contient aucune donnée, adresse ni configuration de l'entreprise. Les exemples utilisent la plage `00-00-5E-00-53-xx`, réservée à la documentation par l'IANA (RFC 7042).

## Ce que le script vérifie

| Contrôle | Pourquoi c'est important | Action |
|---|---|---|
| Format (12 chiffres hexadécimaux) | Une MAC tronquée ou mal copiée ne marchera jamais | Ligne rejetée |
| Doublons, même écrits différemment | `00:00:5E…` et `0000.5e00…` sont le même équipement | Ignoré, signalé |
| Bit I/G (multicast / broadcast) | Ce n'est pas l'adresse d'un équipement : erreur de copie | Ligne rejetée |
| Bit U/L (adresse « locale ») | Souvent une **MAC aléatoire** (smartphones, PC) : elle change, et le MAB cassera | Conservée, mais signalée |
| Fins de ligne Windows, espaces, guillemets | Les exports de tableur en sont pleins | Nettoyés |

## Utilisation

```bash
./mab-import.sh [options] FICHIER      # ou : commande | ./mab-import.sh -
```

| Option | Rôle |
|---|---|
| `-f freeradius` *(défaut)* | Entrées prêtes pour `mods-config/files/authorize` |
| `-f csv` | `mac,libelle` normalisés (pour un tableur ou un autre outil) |
| `-f liste` | Une MAC par ligne |
| `-s nu` / `deux-points` / `tirets` | Forme des MAC en sortie |
| `-o FICHIER` | Écrire dans un fichier |
| `-S` | Mode strict : code de sortie `2` si une ligne est rejetée (pratique dans un pipeline) |

Le fichier d'entrée contient une adresse par ligne, avec un libellé optionnel après une virgule ou un point-virgule. Les lignes vides et les commentaires (`#`) sont ignorés.

## Sécurité : ce qu'il faut savoir sur le MAB

Le MAB est un **compromis**, pas une authentification forte : une adresse MAC se lit sur une étiquette et se change en une commande. Pour limiter le risque, je recommande :

- de placer les équipements MAB dans un **VLAN dédié** (téléphonie, impression), sans accès au réseau des postes ;
- de garder le **802.1X par certificat** pour tout ce qui sait le faire ;
- de surveiller les **refus et les doublons** dans les journaux RADIUS (une même MAC vue sur deux ports en même temps est suspecte).

## Tests

```bash
./tests/run.sh      # 22 tests : formats, contrôles, sorties, codes de retour
```

Les tests et [ShellCheck](https://www.shellcheck.net/) tournent automatiquement à chaque push grâce à GitHub Actions.

---

Alexis Varnier · Master Cybersécurité · [Portfolio](https://portfolio.varnieralexispro.workers.dev) · [LinkedIn](https://www.linkedin.com/in/alexis-varnier-b1261829b/)
