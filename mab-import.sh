#!/usr/bin/env bash
# mab-import.sh — Normalise, vérifie et convertit une liste d'adresses MAC
# pour l'authentification MAB (MAC Authentication Bypass) avec FreeRADIUS.
#
# Né d'un besoin réel pendant mon stage DSI (2026) : intégrer plusieurs centaines
# d'imprimantes et de téléphones IP, qui ne savent pas faire de 802.1X, à partir
# d'exports hétérogènes (tableur, contrôleur réseau, supervision).
# Cette version publique est réécrite de zéro : aucune donnée d'entreprise.
#
# Auteur : Alexis Varnier — https://github.com/ElvTech

set -euo pipefail

VERSION="1.0.0"
FORMAT="freeradius"   # freeradius | csv | liste
STYLE="nu"            # nu (aabbccddeeff) | deux-points (aa:bb:..) | tirets (AA-BB-..)
OUTPUT="-"
STRICT=0

usage() {
  cat <<'USAGE'
Usage : mab-import.sh [options] FICHIER
        commande | mab-import.sh [options] -

Lit des adresses MAC sous n'importe quel format (aa:bb:cc:dd:ee:ff, AA-BB-CC-DD-EE-FF,
aabb.ccdd.eeff, aabbccddeeff), une par ligne. Un libellé optionnel peut suivre,
séparé par une virgule ou un point-virgule (ex. « 00:00:5e:00:53:01;Imprimante RDC »).
Les lignes vides et celles qui commencent par # sont ignorées.

Options :
  -f FORMAT   freeradius (défaut) : entrées prêtes pour mods-config/files/authorize
              csv                 : mac,libelle normalisés
              liste               : une MAC par ligne
  -s STYLE    nu (défaut) | deux-points | tirets   (forme de sortie des MAC)
  -o FICHIER  écrit le résultat dans FICHIER au lieu de la sortie standard
  -S          strict : code de sortie 2 si au moins une ligne est rejetée
  -h          aide        -v  version

Contrôles effectués (le détail part sur la sortie d'erreur) :
  - format invalide                           -> ligne rejetée
  - doublon                                   -> ignoré, signalé
  - adresse multicast / broadcast (bit I/G)   -> rejetée : ce n'est pas un équipement
  - adresse « locale » (bit U/L, MAC aléatoire) -> conservée mais signalée :
    une MAC aléatoire change, le MAB cassera au prochain changement
USAGE
}

die() { echo "erreur : $*" >&2; exit 1; }

while getopts ":f:s:o:Shv" opt; do
  case "$opt" in
    f) FORMAT="$OPTARG" ;;
    s) STYLE="$OPTARG" ;;
    o) OUTPUT="$OPTARG" ;;
    S) STRICT=1 ;;
    h) usage; exit 0 ;;
    v) echo "mab-import $VERSION"; exit 0 ;;
    :) die "l'option -$OPTARG attend une valeur" ;;
    \?) die "option inconnue : -$OPTARG (voir -h)" ;;
  esac
done
shift $((OPTIND - 1))

case "$FORMAT" in freeradius|csv|liste) ;; *) die "format inconnu : $FORMAT" ;; esac
case "$STYLE" in nu|deux-points|tirets) ;; *) die "style inconnu : $STYLE" ;; esac
[[ $# -eq 1 ]] || { usage >&2; exit 1; }
INPUT="$1"
[[ "$INPUT" == "-" || -r "$INPUT" ]] || die "fichier illisible : $INPUT"

# Met une MAC au format choisi à partir de 12 chiffres hexadécimaux minuscules.
formater() {
  local h="$1"
  case "$STYLE" in
    nu) printf '%s' "$h" ;;
    deux-points) printf '%s' "$h" | sed 's/../&:/g; s/:$//' ;;
    tirets) printf '%s' "$h" | tr '[:lower:]' '[:upper:]' | sed 's/../&-/g; s/-$//' ;;
  esac
}

# Nettoie un libellé : pas de guillemets ni de retour chariot dans la sortie.
nettoyer() { printf '%s' "$1" | tr -d '"\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }

declare -A vues=()
n=0; ok=0; rejet=0; doublon=0; locale=0
resultat=""

while IFS= read -r ligne || [[ -n "$ligne" ]]; do
  n=$((n + 1))
  ligne="${ligne%$'\r'}"
  [[ -z "${ligne//[[:space:]]/}" || "$ligne" =~ ^[[:space:]]*# ]] && continue

  brut="${ligne%%[,;]*}"
  libelle=""
  [[ "$ligne" == *[,\;]* ]] && libelle="$(nettoyer "${ligne#*[,;]}")"

  hex="$(printf '%s' "$brut" | tr -d ' \t:.-' | tr '[:upper:]' '[:lower:]')"
  if [[ ! "$hex" =~ ^[0-9a-f]{12}$ ]]; then
    echo "ligne $n : format invalide « $(nettoyer "$brut") »" >&2
    rejet=$((rejet + 1)); continue
  fi

  premier=$((16#${hex:0:2}))
  if (( premier & 1 )); then
    echo "ligne $n : $(formater "$hex") est une adresse multicast/broadcast, rejetée" >&2
    rejet=$((rejet + 1)); continue
  fi
  if [[ -n "${vues[$hex]:-}" ]]; then
    echo "ligne $n : doublon de la ligne ${vues[$hex]} ($(formater "$hex")), ignoré" >&2
    doublon=$((doublon + 1)); continue
  fi
  vues[$hex]=$n
  if (( premier & 2 )); then
    echo "ligne $n : $(formater "$hex") est une adresse locale (MAC aléatoire ?), à vérifier" >&2
    locale=$((locale + 1))
  fi

  mac="$(formater "$hex")"
  case "$FORMAT" in
    freeradius)
      [[ -n "$libelle" ]] && resultat+="# $libelle"$'\n'
      resultat+="$mac"$'\tCleartext-Password := "'"$mac"$'"\n'
      ;;
    csv)   resultat+="$mac,\"$libelle\""$'\n' ;;
    liste) resultat+="$mac"$'\n' ;;
  esac
  ok=$((ok + 1))
done < <(if [[ "$INPUT" == "-" ]]; then cat; else cat -- "$INPUT"; fi)

entete=""
case "$FORMAT" in
  freeradius) entete="# Généré par mab-import $VERSION — $ok équipement(s) en MAB"$'\n' ;;
  csv) entete="mac,libelle"$'\n' ;;
esac

if [[ "$OUTPUT" == "-" ]]; then
  printf '%s%s' "$entete" "$resultat"
else
  printf '%s%s' "$entete" "$resultat" > "$OUTPUT"
fi

echo "bilan : $ok acceptée(s), $rejet rejetée(s), $doublon doublon(s), $locale à vérifier" >&2
(( STRICT && rejet > 0 )) && exit 2
exit 0
